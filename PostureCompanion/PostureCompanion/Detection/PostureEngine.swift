import Foundation

protocol MonotonicClock {
    var now: TimeInterval { get }
}

struct SystemMonotonicClock: MonotonicClock {
    var now: TimeInterval { ProcessInfo.processInfo.systemUptime }
}

struct PostureCalibration: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 2

    let schemaVersion: Int
    let uprightPitchDegrees: Double
    let slouchedPitchDegrees: Double
    let uprightRollDegrees: Double?
    let sideLeanRollDegrees: Double?
    let createdAt: Date

    init(
        uprightPitchDegrees: Double,
        slouchedPitchDegrees: Double,
        uprightRollDegrees: Double? = nil,
        sideLeanRollDegrees: Double? = nil,
        createdAt: Date,
        schemaVersion: Int? = nil
    ) {
        let inferredSchemaVersion = uprightRollDegrees != nil && sideLeanRollDegrees != nil
            ? Self.currentSchemaVersion
            : 1
        self.schemaVersion = schemaVersion ?? inferredSchemaVersion
        self.uprightPitchDegrees = uprightPitchDegrees
        self.slouchedPitchDegrees = slouchedPitchDegrees
        self.uprightRollDegrees = uprightRollDegrees
        self.sideLeanRollDegrees = sideLeanRollDegrees
        self.createdAt = createdAt
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion
        case uprightPitchDegrees
        case slouchedPitchDegrees
        case uprightRollDegrees
        case sideLeanRollDegrees
        case createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion) ?? 1
        uprightPitchDegrees = try container.decode(Double.self, forKey: .uprightPitchDegrees)
        slouchedPitchDegrees = try container.decode(Double.self, forKey: .slouchedPitchDegrees)
        createdAt = try container.decode(Date.self, forKey: .createdAt)

        let decodedUprightRoll = try container.decodeIfPresent(Double.self, forKey: .uprightRollDegrees)
        let decodedSideRoll = try container.decodeIfPresent(Double.self, forKey: .sideLeanRollDegrees)
        uprightRollDegrees = decodedUprightRoll?.isFinite == true ? decodedUprightRoll : nil
        sideLeanRollDegrees = decodedSideRoll?.isFinite == true ? decodedSideRoll : nil
    }

    var separationDegrees: Double {
        abs(slouchedPitchDegrees - uprightPitchDegrees)
    }

    var sideSeparationDegrees: Double? {
        guard let uprightRollDegrees, let sideLeanRollDegrees else { return nil }
        return abs(sideLeanRollDegrees - uprightRollDegrees)
    }

    var supportsRoll: Bool {
        guard let sideSeparationDegrees else { return false }
        return sideSeparationDegrees >= CalibrationCaptureConfiguration.default.minimumSeparationDegrees
    }

    func driftProgress(for pitchDegrees: Double) -> Double {
        forwardSeverity(for: pitchDegrees)
    }

    func forwardSeverity(for pitchDegrees: Double) -> Double {
        let delta = slouchedPitchDegrees - uprightPitchDegrees
        guard abs(delta) > 0.0001 else { return 0 }
        return max(0, (pitchDegrees - uprightPitchDegrees) / delta)
    }

    func sideSeverity(for rollDegrees: Double) -> Double {
        guard supportsRoll,
              let uprightRollDegrees,
              let sideSeparationDegrees,
              sideSeparationDegrees > 0.0001
        else {
            return 0
        }
        return abs(rollDegrees - uprightRollDegrees) / sideSeparationDegrees
    }
}

struct PostureConfiguration: Codable, Equatable, Sendable {
    var smoothingTimeConstant: TimeInterval = 0.35
    var poorEntryFraction = 0.55
    var recoveryFraction = 0.35
    var alertDelay: TimeInterval = 15
    var recoveryDuration: TimeInterval = 1.5
    var staleSampleTimeout: TimeInterval = 2
    var reconnectStabilizationDuration: TimeInterval = 1

    static let `default` = PostureConfiguration()
}

enum PostureSuspensionReason: String, Codable, Equatable, Sendable {
    case notMonitoring
    case uncalibrated
    case calibrating
    case paused
    case snoozed
    case disconnected
    case stabilizing
    case stale
}

enum PostureState: Equatable, Sendable {
    case suspended(PostureSuspensionReason)
    case good
    case pendingPoor(progress: Double)
    case poor
}

enum PostureEvent: Equatable, Sendable {
    case reminderEligible
    case recovered
}

enum PostureAxis: String, Codable, Equatable, Sendable {
    case forwardTilt
    case sideTilt

    var displayName: String {
        switch self {
        case .forwardTilt: "Forward tilt"
        case .sideTilt: "Side tilt"
        }
    }
}

struct PostureSnapshot: Equatable, Sendable {
    let state: PostureState
    let smoothedPitchDegrees: Double?
    let smoothedRollDegrees: Double?
    let driftProgress: Double?
    let forwardSeverity: Double?
    let sideSeverity: Double?
    let overallSeverity: Double?
    let dominantAxis: PostureAxis?

    static let initial = PostureSnapshot(
        state: .suspended(.notMonitoring),
        smoothedPitchDegrees: nil,
        smoothedRollDegrees: nil,
        driftProgress: nil,
        forwardSeverity: nil,
        sideSeverity: nil,
        overallSeverity: nil,
        dominantAxis: nil
    )
}

struct PostureUpdate: Equatable, Sendable {
    let snapshot: PostureSnapshot
    let event: PostureEvent?
}

final class PostureEngine {
    var configuration: PostureConfiguration
    var calibration: PostureCalibration? {
        didSet { reset(to: calibration == nil ? .uncalibrated : .notMonitoring) }
    }

    private(set) var snapshot = PostureSnapshot.initial

    private let clock: MonotonicClock
    private var smoothedPitch: Double?
    private var smoothedRoll: Double?
    private var lastSampleTimestamp: TimeInterval?
    private var pendingPoorStartedAt: TimeInterval?
    private var recoveryStartedAt: TimeInterval?

    init(
        configuration: PostureConfiguration = .default,
        calibration: PostureCalibration? = nil,
        clock: MonotonicClock = SystemMonotonicClock()
    ) {
        self.configuration = configuration
        self.calibration = calibration
        self.clock = clock
        if calibration == nil {
            snapshot = PostureSnapshot(
                state: .suspended(.uncalibrated),
                smoothedPitchDegrees: nil,
                smoothedRollDegrees: nil,
                driftProgress: nil,
                forwardSeverity: nil,
                sideSeverity: nil,
                overallSeverity: nil,
                dominantAxis: nil
            )
        }
    }

    func update(
        sample: HeadphoneOrientationSample,
        suspension: PostureSuspensionReason? = nil
    ) -> PostureUpdate {
        if let suspension {
            reset(to: suspension)
            return PostureUpdate(snapshot: snapshot, event: nil)
        }

        guard let calibration else {
            reset(to: .uncalibrated)
            return PostureUpdate(snapshot: snapshot, event: nil)
        }

        if let lastSampleTimestamp, sample.timestamp <= lastSampleTimestamp {
            return PostureUpdate(snapshot: snapshot, event: nil)
        }

        let filtered = filter(
            pitch: sample.pitchDegrees,
            roll: sample.rollDegrees,
            timestamp: sample.timestamp
        )
        let severity = makeSeverity(
            calibration: calibration,
            pitch: filtered.pitch,
            roll: filtered.roll
        )
        let now = clock.now
        var event: PostureEvent?

        switch snapshot.state {
        case .suspended:
            snapshot = makeSnapshot(state: .good, pitch: filtered.pitch, roll: filtered.roll, severity: severity)
            if severity.overall >= configuration.poorEntryFraction {
                pendingPoorStartedAt = now
                snapshot = makeSnapshot(
                    state: .pendingPoor(progress: pendingProgress(at: now)),
                    pitch: filtered.pitch,
                    roll: filtered.roll,
                    severity: severity
                )
            }

        case .good:
            if severity.overall >= configuration.poorEntryFraction {
                pendingPoorStartedAt = now
                snapshot = makeSnapshot(
                    state: .pendingPoor(progress: pendingProgress(at: now)),
                    pitch: filtered.pitch,
                    roll: filtered.roll,
                    severity: severity
                )
            } else {
                snapshot = makeSnapshot(state: .good, pitch: filtered.pitch, roll: filtered.roll, severity: severity)
            }

        case .pendingPoor:
            if severity.overall <= configuration.recoveryFraction {
                pendingPoorStartedAt = nil
                snapshot = makeSnapshot(state: .good, pitch: filtered.pitch, roll: filtered.roll, severity: severity)
            } else if pendingElapsed(at: now) >= configuration.alertDelay {
                pendingPoorStartedAt = nil
                snapshot = makeSnapshot(state: .poor, pitch: filtered.pitch, roll: filtered.roll, severity: severity)
                event = .reminderEligible
            } else {
                snapshot = makeSnapshot(
                    state: .pendingPoor(progress: pendingProgress(at: now)),
                    pitch: filtered.pitch,
                    roll: filtered.roll,
                    severity: severity
                )
            }

        case .poor:
            if severity.overall <= configuration.recoveryFraction {
                if recoveryStartedAt == nil {
                    recoveryStartedAt = now
                }
                if now - (recoveryStartedAt ?? now) >= configuration.recoveryDuration {
                    recoveryStartedAt = nil
                    snapshot = makeSnapshot(state: .good, pitch: filtered.pitch, roll: filtered.roll, severity: severity)
                    event = .recovered
                } else {
                    snapshot = makeSnapshot(state: .poor, pitch: filtered.pitch, roll: filtered.roll, severity: severity)
                }
            } else {
                recoveryStartedAt = nil
                snapshot = makeSnapshot(state: .poor, pitch: filtered.pitch, roll: filtered.roll, severity: severity)
            }
        }

        return PostureUpdate(snapshot: snapshot, event: event)
    }

    func suspend(_ reason: PostureSuspensionReason) -> PostureSnapshot {
        reset(to: reason)
        return snapshot
    }

    private func filter(
        pitch: Double,
        roll: Double,
        timestamp: TimeInterval
    ) -> (pitch: Double, roll: Double) {
        defer { lastSampleTimestamp = timestamp }
        guard let previousPitch = smoothedPitch,
              let previousRoll = smoothedRoll,
              let lastSampleTimestamp,
              configuration.smoothingTimeConstant > 0
        else {
            smoothedPitch = pitch
            smoothedRoll = roll
            return (pitch, roll)
        }

        let elapsed = min(max(timestamp - lastSampleTimestamp, 0), 1)
        let alpha = 1 - exp(-elapsed / configuration.smoothingTimeConstant)
        let filteredPitch = previousPitch + alpha * (pitch - previousPitch)
        let filteredRoll = previousRoll + alpha * (roll - previousRoll)
        smoothedPitch = filteredPitch
        smoothedRoll = filteredRoll
        return (filteredPitch, filteredRoll)
    }

    private func pendingElapsed(at now: TimeInterval) -> TimeInterval {
        max(0, now - (pendingPoorStartedAt ?? now))
    }

    private func pendingProgress(at now: TimeInterval) -> Double {
        guard configuration.alertDelay > 0 else { return 1 }
        return min(max(pendingElapsed(at: now) / configuration.alertDelay, 0), 1)
    }

    private func makeSeverity(
        calibration: PostureCalibration,
        pitch: Double,
        roll: Double
    ) -> (forward: Double, side: Double, overall: Double, dominant: PostureAxis) {
        let forward = calibration.forwardSeverity(for: pitch)
        let side = calibration.sideSeverity(for: roll)
        let overall = max(forward, side)
        let dominant: PostureAxis = side > forward ? .sideTilt : .forwardTilt
        return (forward, side, overall, dominant)
    }

    private func makeSnapshot(
        state: PostureState,
        pitch: Double,
        roll: Double,
        severity: (forward: Double, side: Double, overall: Double, dominant: PostureAxis)
    ) -> PostureSnapshot {
        PostureSnapshot(
            state: state,
            smoothedPitchDegrees: pitch,
            smoothedRollDegrees: roll,
            driftProgress: severity.overall,
            forwardSeverity: severity.forward,
            sideSeverity: severity.side,
            overallSeverity: severity.overall,
            dominantAxis: severity.dominant
        )
    }

    private func reset(to reason: PostureSuspensionReason) {
        pendingPoorStartedAt = nil
        recoveryStartedAt = nil
        smoothedPitch = nil
        smoothedRoll = nil
        lastSampleTimestamp = nil
        snapshot = PostureSnapshot(
            state: .suspended(reason),
            smoothedPitchDegrees: nil,
            smoothedRollDegrees: nil,
            driftProgress: nil,
            forwardSeverity: nil,
            sideSeverity: nil,
            overallSeverity: nil,
            dominantAxis: nil
        )
    }
}
