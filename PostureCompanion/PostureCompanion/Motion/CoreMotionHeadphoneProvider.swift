import CoreMotion
import Foundation

final class CoreMotionHeadphoneProvider: NSObject, HeadphoneMotionProviding {
    var onSample: ((HeadphoneOrientationSample) -> Void)?
    var onStatusChange: ((HeadphoneMotionStatus) -> Void)?
    var onConnectionChange: ((HeadphoneConnectionState) -> Void)?

    private(set) var status = HeadphoneMotionStatus(
        authorization: .notDetermined,
        availability: .unknown
    )
    private(set) var connectionState: HeadphoneConnectionState = .idle
    private(set) var isMonitoring = false

    private let manager: CMHeadphoneMotionManager
    private let motionQueue: OperationQueue = {
        let queue = OperationQueue()
        queue.name = "app.unshrimp.posture.motion"
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInteractive
        return queue
    }()

    init(manager: CMHeadphoneMotionManager = CMHeadphoneMotionManager()) {
        self.manager = manager
        super.init()
        manager.delegate = self
        refreshStatus()
    }

    func refreshStatus() {
        let authorization = MotionAuthorizationState(
            CMHeadphoneMotionManager.authorizationStatus()
        )
        let availability: HeadphoneMotionAvailability = manager.isDeviceMotionAvailable
            ? .available
            : .unavailable

        status = HeadphoneMotionStatus(
            authorization: authorization,
            availability: availability
        )
        onStatusChange?(status)
    }

    func startMonitoring() {
        guard !isMonitoring else { return }

        refreshStatus()
        guard manager.isDeviceMotionAvailable else {
            updateConnection(.disconnected)
            return
        }

        isMonitoring = true
        updateConnection(.connecting)
        manager.startConnectionStatusUpdates()
        manager.startDeviceMotionUpdates(to: motionQueue) { [weak self] motion, error in
            guard let self else { return }

            if let error {
                self.updateConnection(.failed(error.localizedDescription))
                return
            }

            guard let motion,
                  let sample = HeadphoneOrientationSample(
                    pitchRadians: motion.attitude.pitch,
                    rollRadians: motion.attitude.roll,
                    yawRadians: motion.attitude.yaw,
                    timestamp: motion.timestamp
                  )
            else {
                return
            }

            // macOS can finalize headphone-motion authorization after the
            // initial start calls return. The first sample proves that access
            // is active, so refresh a still-undetermined cached status now.
            if self.status.authorization == .notDetermined {
                self.refreshStatus()
            }

            if self.connectionState != .connected {
                self.updateConnection(.connected)
            }
            self.onSample?(sample)
        }
        refreshStatus()
    }

    func stopMonitoring() {
        guard isMonitoring else { return }
        manager.stopDeviceMotionUpdates()
        manager.stopConnectionStatusUpdates()
        isMonitoring = false
        updateConnection(.idle)
        refreshStatus()
    }

    private func updateConnection(_ state: HeadphoneConnectionState) {
        connectionState = state
        onConnectionChange?(state)
    }
}

extension CoreMotionHeadphoneProvider: CMHeadphoneMotionManagerDelegate {
    func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        updateConnection(.connected)
        refreshStatus()
    }

    func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        updateConnection(.disconnected)
        refreshStatus()
    }
}
