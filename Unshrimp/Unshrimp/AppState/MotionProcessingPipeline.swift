import Foundation

final class MotionProcessingPipeline: @unchecked Sendable {
    struct Snapshot: Sendable {
        let latestSample: HeadphoneOrientationSample?
        let latestSampleReceivedAt: Date?
        let totalSamples: Int
        let posture: PostureSnapshot
        let events: [PostureEvent]
        let capturePose: CalibrationPose?
        let captureProgress: Double
        let completedCapture: CalibrationCaptureSummary?
        let captureError: CalibrationError?
    }

    private let lock = NSLock()
    private let engine: PostureEngine
    private var suspension: PostureSuspensionReason?
    private var latestSample: HeadphoneOrientationSample?
    private var latestSampleReceivedAt: Date?
    private var totalSamples = 0
    private var events: [PostureEvent] = []
    private var captureSession: CalibrationCaptureSession?
    private var completedCapture: CalibrationCaptureSummary?
    private var captureError: CalibrationError?

    init(
        configuration: PostureConfiguration,
        calibration: PostureCalibration?,
        clock: MonotonicClock
    ) {
        engine = PostureEngine(
            configuration: configuration,
            calibration: calibration,
            clock: clock
        )
        suspension = calibration == nil ? .uncalibrated : .notMonitoring
    }

    func process(_ sample: HeadphoneOrientationSample) {
        lock.lock()
        latestSample = sample
        latestSampleReceivedAt = Date()
        totalSamples += 1

        if let captureSession {
            captureSession.add(sample)
            if captureSession.isComplete {
                do {
                    completedCapture = try captureSession.finish()
                } catch let error as CalibrationError {
                    captureError = error
                } catch {
                    captureError = .notEnoughSamples(required: 1, actual: 0)
                }
                self.captureSession = nil
            }
            lock.unlock()
            return
        }

        let update = engine.update(sample: sample, suspension: suspension)
        if let event = update.event {
            events.append(event)
        }
        lock.unlock()
    }

    func setSuspension(_ reason: PostureSuspensionReason?) {
        lock.lock()
        guard suspension != reason else {
            lock.unlock()
            return
        }
        suspension = reason
        if let reason {
            _ = engine.suspend(reason)
        }
        lock.unlock()
    }

    func setCalibration(_ calibration: PostureCalibration?) {
        lock.lock()
        engine.calibration = calibration
        lock.unlock()
    }

    func setConfiguration(_ configuration: PostureConfiguration) {
        lock.lock()
        engine.configuration = configuration
        lock.unlock()
    }

    func beginCapture(
        _ pose: CalibrationPose,
        configuration: CalibrationCaptureConfiguration = .default
    ) {
        lock.lock()
        completedCapture = nil
        captureError = nil
        captureSession = CalibrationCaptureSession(
            pose: pose,
            configuration: configuration
        )
        suspension = .calibrating
        _ = engine.suspend(.calibrating)
        lock.unlock()
    }

    func cancelCapture() {
        lock.lock()
        captureSession = nil
        completedCapture = nil
        captureError = nil
        lock.unlock()
    }

    func drainSnapshot() -> Snapshot {
        lock.lock()
        let snapshot = Snapshot(
            latestSample: latestSample,
            latestSampleReceivedAt: latestSampleReceivedAt,
            totalSamples: totalSamples,
            posture: engine.snapshot,
            events: events,
            capturePose: captureSession?.pose,
            captureProgress: captureSession?.progress ?? 0,
            completedCapture: completedCapture,
            captureError: captureError
        )
        events.removeAll(keepingCapacity: true)
        completedCapture = nil
        captureError = nil
        lock.unlock()
        return snapshot
    }
}
