import CoreMotion
import Foundation

enum MotionAuthorizationState: String, Equatable, Sendable {
    case notDetermined
    case authorized
    case denied
    case restricted
    case unavailable

    init(_ status: CMAuthorizationStatus) {
        switch status {
        case .notDetermined:
            self = .notDetermined
        case .authorized:
            self = .authorized
        case .denied:
            self = .denied
        case .restricted:
            self = .restricted
        @unknown default:
            self = .unavailable
        }
    }

    var displayName: String {
        switch self {
        case .notDetermined: "Not requested"
        case .authorized: "Authorized"
        case .denied: "Denied"
        case .restricted: "Restricted"
        case .unavailable: "Unavailable"
        }
    }
}

enum HeadphoneMotionAvailability: String, Equatable, Sendable {
    case unknown
    case available
    case unavailable

    var displayName: String {
        rawValue.capitalized
    }
}

enum HeadphoneConnectionState: Equatable, Sendable {
    case idle
    case connecting
    case connected
    case disconnected
    case failed(String)

    var displayName: String {
        switch self {
        case .idle: "Idle"
        case .connecting: "Connecting"
        case .connected: "Connected"
        case .disconnected: "Disconnected"
        case .failed(let message): "Error: \(message)"
        }
    }
}

struct HeadphoneOrientationSample: Equatable, Sendable {
    let pitchDegrees: Double
    let rollDegrees: Double
    let yawDegrees: Double
    let timestamp: TimeInterval

    init?(
        pitchRadians: Double,
        rollRadians: Double,
        yawRadians: Double,
        timestamp: TimeInterval
    ) {
        let values = [pitchRadians, rollRadians, yawRadians, timestamp]
        guard values.allSatisfy(\.isFinite) else { return nil }

        let validAngleRange = -Double.pi ... Double.pi
        guard validAngleRange.contains(pitchRadians),
              validAngleRange.contains(rollRadians),
              validAngleRange.contains(yawRadians),
              timestamp >= 0
        else {
            return nil
        }

        pitchDegrees = pitchRadians * 180 / .pi
        rollDegrees = rollRadians * 180 / .pi
        yawDegrees = yawRadians * 180 / .pi
        self.timestamp = timestamp
    }
}

struct HeadphoneMotionStatus: Equatable, Sendable {
    let authorization: MotionAuthorizationState
    let availability: HeadphoneMotionAvailability
}
