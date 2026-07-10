import XCTest
@testable import PostureCompanion

private final class ManualClock: MonotonicClock {
    var now: TimeInterval = 0
}

final class PostureEngineTests: XCTestCase {
    private let calibration = PostureCalibration(
        uprightPitchDegrees: 5,
        slouchedPitchDegrees: -25,
        uprightRollDegrees: 20,
        sideLeanRollDegrees: -10,
        createdAt: Date(timeIntervalSince1970: 0)
    )

    private let pitchOnlyCalibration = PostureCalibration(
        uprightPitchDegrees: 5,
        slouchedPitchDegrees: -25,
        createdAt: Date(timeIntervalSince1970: 0)
    )

    func testCalibrationNormalizesEitherPitchDirection() {
        XCTAssertEqual(calibration.driftProgress(for: 5), 0, accuracy: 0.0001)
        XCTAssertEqual(calibration.driftProgress(for: -10), 0.5, accuracy: 0.0001)
        XCTAssertEqual(calibration.driftProgress(for: -25), 1, accuracy: 0.0001)
        XCTAssertEqual(calibration.sideSeverity(for: -10), 1, accuracy: 0.0001)
        XCTAssertEqual(calibration.sideSeverity(for: 50), 1, accuracy: 0.0001)

        let opposite = PostureCalibration(
            uprightPitchDegrees: -5,
            slouchedPitchDegrees: 25,
            createdAt: Date(timeIntervalSince1970: 0)
        )
        XCTAssertEqual(opposite.driftProgress(for: 10), 0.5, accuracy: 0.0001)
    }

    func testLegacyPitchOnlyCalibrationKeepsSideSeverityAtZero() throws {
        let engine = PostureEngine(configuration: instantConfig(), calibration: pitchOnlyCalibration)

        let update = engine.update(sample: try sample(pitch: 5, roll: 80, timestamp: 0.1))

        XCTAssertEqual(update.snapshot.state, .good)
        XCTAssertEqual(try XCTUnwrap(update.snapshot.forwardSeverity), 0, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(update.snapshot.sideSeverity), 0, accuracy: 0.001)
        XCTAssertEqual(update.snapshot.dominantAxis, .forwardTilt)
    }

    func testSustainedRollOnlyLeanEmitsReminder() throws {
        let clock = ManualClock()
        var config = instantConfig()
        config.alertDelay = 2
        let engine = PostureEngine(configuration: config, calibration: calibration, clock: clock)

        var update = engine.update(sample: try sample(pitch: 5, roll: 50, timestamp: 0.1))
        XCTAssertPending(update.snapshot.state)
        XCTAssertEqual(update.snapshot.dominantAxis, .sideTilt)
        XCTAssertEqual(try XCTUnwrap(update.snapshot.sideSeverity), 1, accuracy: 0.001)

        clock.now = 2.1
        update = engine.update(sample: try sample(pitch: 5, roll: 50, timestamp: 2.2))
        XCTAssertEqual(update.snapshot.state, .poor)
        XCTAssertEqual(update.event, .reminderEligible)
        XCTAssertEqual(update.snapshot.dominantAxis, .sideTilt)
    }

    func testBriefLateralLeanReturnsToGoodWithoutReminder() throws {
        let clock = ManualClock()
        var config = instantConfig()
        config.alertDelay = 2
        let engine = PostureEngine(configuration: config, calibration: calibration, clock: clock)

        _ = engine.update(sample: try sample(pitch: 5, roll: 20, timestamp: 0.1))
        var update = engine.update(sample: try sample(pitch: 5, roll: 50, timestamp: 0.2))
        XCTAssertPending(update.snapshot.state)

        clock.now = 1
        update = engine.update(sample: try sample(pitch: 5, roll: 20, timestamp: 1.2))
        XCTAssertEqual(update.snapshot.state, .good)
        XCTAssertNil(update.event)
    }

    func testRollSeverityIsSymmetricAcrossLeftAndRight() throws {
        let engine = PostureEngine(configuration: instantConfig(), calibration: calibration)

        let left = engine.update(sample: try sample(pitch: 5, roll: -10, timestamp: 0.1))
        let right = engine.update(sample: try sample(pitch: 5, roll: 50, timestamp: 0.2))

        XCTAssertEqual(try XCTUnwrap(left.snapshot.sideSeverity), 1, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(right.snapshot.sideSeverity), 1, accuracy: 0.001)
    }

    func testMixedPostureUsesGreaterSeverityAsDominantAxis() throws {
        let engine = PostureEngine(configuration: instantConfig(), calibration: calibration)

        var update = engine.update(sample: try sample(pitch: -10, roll: 26, timestamp: 0.1))
        XCTAssertEqual(try XCTUnwrap(update.snapshot.forwardSeverity), 0.5, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(update.snapshot.sideSeverity), 0.2, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(update.snapshot.overallSeverity), 0.5, accuracy: 0.001)
        XCTAssertEqual(update.snapshot.dominantAxis, .forwardTilt)

        update = engine.update(sample: try sample(pitch: -1, roll: -7, timestamp: 0.2))
        XCTAssertEqual(try XCTUnwrap(update.snapshot.forwardSeverity), 0.2, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(update.snapshot.sideSeverity), 0.9, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(update.snapshot.overallSeverity), 0.9, accuracy: 0.001)
        XCTAssertEqual(update.snapshot.dominantAxis, .sideTilt)
    }

    func testYawOnlyMovementDoesNotAffectClassification() throws {
        let engine = PostureEngine(configuration: instantConfig(), calibration: calibration)

        _ = engine.update(sample: try sample(pitch: 5, roll: 20, yaw: -90, timestamp: 0.1))
        let update = engine.update(sample: try sample(pitch: 5, roll: 20, yaw: 90, timestamp: 0.2))

        XCTAssertEqual(update.snapshot.state, .good)
        XCTAssertEqual(try XCTUnwrap(update.snapshot.overallSeverity), 0, accuracy: 0.001)
    }

    func testBriefGlanceReturnsToGoodWithoutReminder() throws {
        let clock = ManualClock()
        var config = PostureConfiguration.default
        config.smoothingTimeConstant = 0
        config.alertDelay = 2
        let engine = PostureEngine(configuration: config, calibration: calibration, clock: clock)

        _ = engine.update(sample: try sample(pitch: 5, timestamp: 0.1))
        var update = engine.update(sample: try sample(pitch: -20, timestamp: 0.2))
        XCTAssertPending(update.snapshot.state)

        clock.now = 1
        update = engine.update(sample: try sample(pitch: 5, timestamp: 1.2))
        XCTAssertEqual(update.snapshot.state, .good)
        XCTAssertNil(update.event)
    }

    func testSustainedDriftEmitsOneReminder() throws {
        let clock = ManualClock()
        var config = PostureConfiguration.default
        config.smoothingTimeConstant = 0
        config.alertDelay = 2
        let engine = PostureEngine(configuration: config, calibration: calibration, clock: clock)

        _ = engine.update(sample: try sample(pitch: -20, timestamp: 0.1))
        clock.now = 2.1
        var update = engine.update(sample: try sample(pitch: -20, timestamp: 2.2))
        XCTAssertEqual(update.snapshot.state, .poor)
        XCTAssertEqual(update.event, .reminderEligible)

        clock.now = 4
        update = engine.update(sample: try sample(pitch: -20, timestamp: 4.1))
        XCTAssertEqual(update.snapshot.state, .poor)
        XCTAssertNil(update.event)
    }

    func testPoorStateRequiresSustainedRecovery() throws {
        let clock = ManualClock()
        var config = PostureConfiguration.default
        config.smoothingTimeConstant = 0
        config.alertDelay = 0
        config.recoveryDuration = 1
        let engine = PostureEngine(configuration: config, calibration: calibration, clock: clock)

        _ = engine.update(sample: try sample(pitch: -20, timestamp: 0.1))
        clock.now = 0.1
        _ = engine.update(sample: try sample(pitch: -20, timestamp: 0.2))

        clock.now = 1
        var update = engine.update(sample: try sample(pitch: 5, timestamp: 1.1))
        XCTAssertEqual(update.snapshot.state, .poor)

        clock.now = 2.1
        update = engine.update(sample: try sample(pitch: 5, timestamp: 2.2))
        XCTAssertEqual(update.snapshot.state, .good)
        XCTAssertEqual(update.event, .recovered)
    }

    func testThresholdChatterUsesRecoveryHysteresis() throws {
        let clock = ManualClock()
        var config = PostureConfiguration.default
        config.smoothingTimeConstant = 0
        config.alertDelay = 3
        let engine = PostureEngine(configuration: config, calibration: calibration, clock: clock)

        _ = engine.update(sample: try sample(pitch: -20, timestamp: 0.1))
        clock.now = 1
        var update = engine.update(sample: try sample(pitch: -8, timestamp: 1.1))
        XCTAssertPending(update.snapshot.state)

        update = engine.update(sample: try sample(pitch: 0, timestamp: 1.2))
        XCTAssertEqual(update.snapshot.state, .good)
    }

    func testSuspensionClearsPendingTime() throws {
        let clock = ManualClock()
        var config = PostureConfiguration.default
        config.smoothingTimeConstant = 0
        config.alertDelay = 2
        let engine = PostureEngine(configuration: config, calibration: calibration, clock: clock)

        _ = engine.update(sample: try sample(pitch: -20, timestamp: 0.1))
        XCTAssertEqual(engine.suspend(.disconnected), .init(
            state: .suspended(.disconnected),
            smoothedPitchDegrees: nil,
            smoothedRollDegrees: nil,
            driftProgress: nil,
            forwardSeverity: nil,
            sideSeverity: nil,
            overallSeverity: nil,
            dominantAxis: nil
        ))

        clock.now = 10
        var update = engine.update(sample: try sample(pitch: -20, timestamp: 10.1))
        XCTAssertPending(update.snapshot.state)
        XCTAssertNil(update.event)

        clock.now = 12.1
        update = engine.update(sample: try sample(pitch: -20, timestamp: 12.2))
        XCTAssertEqual(update.event, .reminderEligible)
    }

    func testTimeBasedSmoothingIsCadenceIndependent() throws {
        var config = PostureConfiguration.default
        config.smoothingTimeConstant = 0.35
        config.poorEntryFraction = 10

        let slow = PostureEngine(configuration: config, calibration: calibration)
        let fast = PostureEngine(configuration: config, calibration: calibration)
        _ = slow.update(sample: try sample(pitch: 5, timestamp: 0))
        _ = fast.update(sample: try sample(pitch: 5, timestamp: 0))

        var slowUpdate = PostureUpdate(snapshot: .initial, event: nil)
        for index in 1...10 {
            slowUpdate = slow.update(sample: try sample(pitch: -25, timestamp: Double(index) / 10))
        }

        var fastUpdate = PostureUpdate(snapshot: .initial, event: nil)
        for index in 1...50 {
            fastUpdate = fast.update(sample: try sample(pitch: -25, timestamp: Double(index) / 50))
        }

        XCTAssertEqual(
            try XCTUnwrap(slowUpdate.snapshot.smoothedPitchDegrees),
            try XCTUnwrap(fastUpdate.snapshot.smoothedPitchDegrees),
            accuracy: 0.0001
        )
        XCTAssertEqual(
            try XCTUnwrap(slowUpdate.snapshot.smoothedRollDegrees),
            try XCTUnwrap(fastUpdate.snapshot.smoothedRollDegrees),
            accuracy: 0.0001
        )
    }

    func testRollPendingIsSuspendedByPauseLikeStates() throws {
        for reason in [
            PostureSuspensionReason.paused,
            .snoozed,
            .disconnected,
            .calibrating,
            .stale,
            .stabilizing
        ] {
            let clock = ManualClock()
            var config = instantConfig()
            config.alertDelay = 2
            let engine = PostureEngine(configuration: config, calibration: calibration, clock: clock)

            _ = engine.update(sample: try sample(pitch: 5, roll: 50, timestamp: 0.1))
            XCTAssertPending(engine.snapshot.state)
            _ = engine.update(sample: try sample(pitch: 5, roll: 50, timestamp: 0.2), suspension: reason)

            clock.now = 10
            let update = engine.update(sample: try sample(pitch: 5, roll: 50, timestamp: 10.1))
            XCTAssertPending(update.snapshot.state)
            XCTAssertNil(update.event, "Suspension \(reason) must reset the old pending timer.")
        }
    }

    private func instantConfig() -> PostureConfiguration {
        var config = PostureConfiguration.default
        config.smoothingTimeConstant = 0
        return config
    }

    private func sample(
        pitch degrees: Double,
        roll: Double = 20,
        yaw: Double = 0,
        timestamp: TimeInterval
    ) throws -> HeadphoneOrientationSample {
        try XCTUnwrap(
            HeadphoneOrientationSample(
                pitchRadians: degrees * .pi / 180,
                rollRadians: roll * .pi / 180,
                yawRadians: yaw * .pi / 180,
                timestamp: timestamp
            )
        )
    }

    private func XCTAssertPending(
        _ state: PostureState,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        guard case .pendingPoor = state else {
            XCTFail("Expected pendingPoor, got \(state)", file: file, line: line)
            return
        }
    }
}
