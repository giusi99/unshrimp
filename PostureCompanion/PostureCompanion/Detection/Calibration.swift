import Foundation

enum CalibrationPose: String, Codable, Equatable, Sendable {
    case upright
    case slouched
    case sideLean
}

struct CalibrationCaptureConfiguration: Equatable, Sendable {
    var duration: TimeInterval = 3
    var minimumSamples = 30
    var maximumStandardDeviationDegrees: Double = 3
    var minimumSeparationDegrees: Double = 8

    static let `default` = CalibrationCaptureConfiguration()
}

struct CalibrationCaptureSummary: Equatable, Sendable {
    let pose: CalibrationPose
    let baselinePitchDegrees: Double
    let baselineRollDegrees: Double
    let pitchStandardDeviationDegrees: Double
    let rollStandardDeviationDegrees: Double
    let sampleCount: Int

    init(
        pose: CalibrationPose,
        baselinePitchDegrees: Double,
        baselineRollDegrees: Double = 0,
        pitchStandardDeviationDegrees: Double,
        rollStandardDeviationDegrees: Double? = nil,
        sampleCount: Int
    ) {
        self.pose = pose
        self.baselinePitchDegrees = baselinePitchDegrees
        self.baselineRollDegrees = baselineRollDegrees
        self.pitchStandardDeviationDegrees = pitchStandardDeviationDegrees
        self.rollStandardDeviationDegrees = rollStandardDeviationDegrees ?? pitchStandardDeviationDegrees
        self.sampleCount = sampleCount
    }

    var standardDeviationDegrees: Double {
        pitchStandardDeviationDegrees
    }
}

enum CalibrationError: Error, Equatable, LocalizedError {
    case notEnoughSamples(required: Int, actual: Int)
    case captureTooShort(required: TimeInterval, actual: TimeInterval)
    case unstable(standardDeviation: Double, maximum: Double)
    case posesTooSimilar(separation: Double, minimum: Double)
    case sideLeanTooSimilar(separation: Double, minimum: Double)

    var errorDescription: String? {
        switch self {
        case .notEnoughSamples(let required, let actual):
            "Only \(actual) motion samples were captured; \(required) are required."
        case .captureTooShort(let required, let actual):
            "Hold the pose for \(required.formatted(.number.precision(.fractionLength(1)))) seconds (captured \(actual.formatted(.number.precision(.fractionLength(1)))))."
        case .unstable(let deviation, let maximum):
            "The pose moved too much (variation \(deviation.formatted(.number.precision(.fractionLength(1))))°, maximum \(maximum.formatted(.number.precision(.fractionLength(1))))°)."
        case .posesTooSimilar(let separation, let minimum):
            "Good and slouched poses differ by only \(separation.formatted(.number.precision(.fractionLength(1))))°; at least \(minimum.formatted(.number.precision(.fractionLength(1))))° is required."
        case .sideLeanTooSimilar(let separation, let minimum):
            "Upright and side-lean poses differ by only \(separation.formatted(.number.precision(.fractionLength(1))))° of roll; at least \(minimum.formatted(.number.precision(.fractionLength(1))))° is required."
        }
    }
}

final class CalibrationCaptureSession {
    let pose: CalibrationPose
    let configuration: CalibrationCaptureConfiguration

    private var samples: [HeadphoneOrientationSample] = []

    init(
        pose: CalibrationPose,
        configuration: CalibrationCaptureConfiguration = .default
    ) {
        self.pose = pose
        self.configuration = configuration
    }

    var progress: Double {
        guard let first = samples.first, let last = samples.last else { return 0 }
        guard configuration.duration > 0 else { return 1 }
        return min(max((last.timestamp - first.timestamp) / configuration.duration, 0), 1)
    }

    var isComplete: Bool {
        progress >= 1 && samples.count >= configuration.minimumSamples
    }

    func add(_ sample: HeadphoneOrientationSample) {
        guard let previous = samples.last else {
            samples.append(sample)
            return
        }
        guard sample.timestamp > previous.timestamp else { return }
        samples.append(sample)
    }

    func finish() throws -> CalibrationCaptureSummary {
        guard samples.count >= configuration.minimumSamples else {
            throw CalibrationError.notEnoughSamples(
                required: configuration.minimumSamples,
                actual: samples.count
            )
        }

        let duration = (samples.last?.timestamp ?? 0) - (samples.first?.timestamp ?? 0)
        guard duration >= configuration.duration else {
            throw CalibrationError.captureTooShort(
                required: configuration.duration,
                actual: max(duration, 0)
            )
        }

        let pitches = samples.map(\.pitchDegrees).sorted()
        let rolls = samples.map(\.rollDegrees).sorted()
        let pitchMedian = Self.median(pitches)
        let rollMedian = Self.median(rolls)
        let pitchDeviation = Self.robustStandardDeviation(pitches)
        let rollDeviation = Self.robustStandardDeviation(rolls)
        let relevantDeviation: Double
        switch pose {
        case .upright:
            relevantDeviation = max(pitchDeviation, rollDeviation)
        case .slouched:
            relevantDeviation = pitchDeviation
        case .sideLean:
            relevantDeviation = rollDeviation
        }

        guard relevantDeviation <= configuration.maximumStandardDeviationDegrees else {
            throw CalibrationError.unstable(
                standardDeviation: relevantDeviation,
                maximum: configuration.maximumStandardDeviationDegrees
            )
        }

        return CalibrationCaptureSummary(
            pose: pose,
            baselinePitchDegrees: pitchMedian,
            baselineRollDegrees: rollMedian,
            pitchStandardDeviationDegrees: pitchDeviation,
            rollStandardDeviationDegrees: rollDeviation,
            sampleCount: samples.count
        )
    }

    private static func median(_ values: [Double]) -> Double {
        guard !values.isEmpty else { return 0 }
        let middle = values.count / 2
        if values.count.isMultiple(of: 2) {
            return (values[middle - 1] + values[middle]) / 2
        }
        return values[middle]
    }

    private static func robustStandardDeviation(_ sortedValues: [Double]) -> Double {
        guard !sortedValues.isEmpty else { return 0 }
        let lowerQuartile = sortedValues[sortedValues.count / 4]
        let upperQuartile = sortedValues[(sortedValues.count * 3) / 4]
        return (upperQuartile - lowerQuartile) / 1.349
    }
}

enum CalibrationBuilder {
    static func build(
        upright: CalibrationCaptureSummary,
        slouched: CalibrationCaptureSummary,
        minimumSeparationDegrees: Double = CalibrationCaptureConfiguration.default.minimumSeparationDegrees,
        createdAt: Date = Date()
    ) throws -> PostureCalibration {
        let separation = abs(
            slouched.baselinePitchDegrees - upright.baselinePitchDegrees
        )
        guard separation >= minimumSeparationDegrees else {
            throw CalibrationError.posesTooSimilar(
                separation: separation,
                minimum: minimumSeparationDegrees
            )
        }

        return PostureCalibration(
            uprightPitchDegrees: upright.baselinePitchDegrees,
            slouchedPitchDegrees: slouched.baselinePitchDegrees,
            createdAt: createdAt
        )
    }

    static func build(
        upright: CalibrationCaptureSummary,
        slouched: CalibrationCaptureSummary,
        sideLean: CalibrationCaptureSummary,
        minimumSeparationDegrees: Double = CalibrationCaptureConfiguration.default.minimumSeparationDegrees,
        createdAt: Date = Date()
    ) throws -> PostureCalibration {
        let pitchSeparation = abs(
            slouched.baselinePitchDegrees - upright.baselinePitchDegrees
        )
        guard pitchSeparation >= minimumSeparationDegrees else {
            throw CalibrationError.posesTooSimilar(
                separation: pitchSeparation,
                minimum: minimumSeparationDegrees
            )
        }

        let rollSeparation = abs(
            sideLean.baselineRollDegrees - upright.baselineRollDegrees
        )
        guard rollSeparation >= minimumSeparationDegrees else {
            throw CalibrationError.sideLeanTooSimilar(
                separation: rollSeparation,
                minimum: minimumSeparationDegrees
            )
        }

        return PostureCalibration(
            uprightPitchDegrees: upright.baselinePitchDegrees,
            slouchedPitchDegrees: slouched.baselinePitchDegrees,
            uprightRollDegrees: upright.baselineRollDegrees,
            sideLeanRollDegrees: sideLean.baselineRollDegrees,
            createdAt: createdAt,
            schemaVersion: PostureCalibration.currentSchemaVersion
        )
    }
}
