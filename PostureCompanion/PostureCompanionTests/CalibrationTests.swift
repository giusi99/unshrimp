import XCTest
@testable import PostureCompanion

final class CalibrationTests: XCTestCase {
    func testStableCaptureUsesRobustMedian() throws {
        var config = CalibrationCaptureConfiguration.default
        config.duration = 1
        config.minimumSamples = 10
        let session = CalibrationCaptureSession(pose: .upright, configuration: config)

        for index in 0...10 {
            let pitch = index == 5 ? 40.0 : 8.0 + Double(index % 2) * 0.2
            session.add(try sample(pitch: pitch, timestamp: Double(index) / 10))
        }

        let summary = try session.finish()
        XCTAssertEqual(summary.baselinePitchDegrees, 8.1, accuracy: 0.2)
        XCTAssertLessThan(summary.standardDeviationDegrees, 1)
        XCTAssertEqual(summary.baselineRollDegrees, 0, accuracy: 0.001)
    }

    func testUnstableCaptureIsRejected() throws {
        var config = CalibrationCaptureConfiguration.default
        config.duration = 1
        config.minimumSamples = 10
        config.maximumStandardDeviationDegrees = 1
        let session = CalibrationCaptureSession(pose: .upright, configuration: config)

        for index in 0...10 {
            session.add(try sample(
                pitch: index.isMultiple(of: 2) ? -5 : 10,
                timestamp: Double(index) / 10
            ))
        }

        XCTAssertThrowsError(try session.finish()) { error in
            guard case CalibrationError.unstable = error else {
                return XCTFail("Expected unstable error, got \(error)")
            }
        }
    }

    func testSideLeanCaptureValidatesRollStability() throws {
        var config = CalibrationCaptureConfiguration.default
        config.duration = 1
        config.minimumSamples = 10
        config.maximumStandardDeviationDegrees = 1
        let session = CalibrationCaptureSession(pose: .sideLean, configuration: config)

        for index in 0...10 {
            session.add(try sample(
                pitch: 8,
                roll: index.isMultiple(of: 2) ? -10 : 10,
                timestamp: Double(index) / 10
            ))
        }

        XCTAssertThrowsError(try session.finish()) { error in
            guard case CalibrationError.unstable = error else {
                return XCTFail("Expected unstable error, got \(error)")
            }
        }
    }

    func testTooSimilarPosesAreRejected() {
        let upright = summary(.upright, pitch: 8)
        let slouched = summary(.slouched, pitch: 3)

        XCTAssertThrowsError(try CalibrationBuilder.build(
            upright: upright,
            slouched: slouched,
            minimumSeparationDegrees: 8
        )) { error in
            XCTAssertEqual(
                error as? CalibrationError,
                .posesTooSimilar(separation: 5, minimum: 8)
            )
        }
    }

    func testBuildsDirectionAgnosticCalibration() throws {
        let calibration = try CalibrationBuilder.build(
            upright: summary(.upright, pitch: 8),
            slouched: summary(.slouched, pitch: -12),
            minimumSeparationDegrees: 8,
            createdAt: Date(timeIntervalSince1970: 10)
        )

        XCTAssertEqual(calibration.uprightPitchDegrees, 8)
        XCTAssertEqual(calibration.slouchedPitchDegrees, -12)
        XCTAssertEqual(calibration.driftProgress(for: -2), 0.5, accuracy: 0.001)
        XCTAssertFalse(calibration.supportsRoll)
        XCTAssertEqual(calibration.schemaVersion, 1)
    }

    func testRecordedRollTrialsClearActivationGate() throws {
        let trials: [(upright: Double, left: Double, right: Double)] = [
            (23.1, -4.1, 41.5),
            (25.0, -6.5, 47.5),
            (24.0, -5.0, 53.0)
        ]

        for trial in trials {
            let leftCalibration = try CalibrationBuilder.build(
                upright: summary(.upright, pitch: 17, roll: trial.upright),
                slouched: summary(.slouched, pitch: 2, roll: trial.upright),
                sideLean: summary(.sideLean, pitch: 17, roll: trial.left),
                minimumSeparationDegrees: 8,
                createdAt: Date(timeIntervalSince1970: 1)
            )
            XCTAssertTrue(leftCalibration.supportsRoll)
            XCTAssertGreaterThanOrEqual(try XCTUnwrap(leftCalibration.sideSeparationDegrees), 8)

            let rightCalibration = try CalibrationBuilder.build(
                upright: summary(.upright, pitch: 17, roll: trial.upright),
                slouched: summary(.slouched, pitch: 2, roll: trial.upright),
                sideLean: summary(.sideLean, pitch: 17, roll: trial.right),
                minimumSeparationDegrees: 8,
                createdAt: Date(timeIntervalSince1970: 1)
            )
            XCTAssertTrue(rightCalibration.supportsRoll)
            XCTAssertGreaterThanOrEqual(try XCTUnwrap(rightCalibration.sideSeparationDegrees), 8)
        }
    }

    func testTooSimilarSideLeanDoesNotEnableRollCalibration() {
        XCTAssertThrowsError(try CalibrationBuilder.build(
            upright: summary(.upright, pitch: 8, roll: 24),
            slouched: summary(.slouched, pitch: -12, roll: 24),
            sideLean: summary(.sideLean, pitch: 8, roll: 29),
            minimumSeparationDegrees: 8
        )) { error in
            XCTAssertEqual(
                error as? CalibrationError,
                .sideLeanTooSimilar(separation: 5, minimum: 8)
            )
        }
    }

    func testBuildsPitchAndRollCalibration() throws {
        let calibration = try CalibrationBuilder.build(
            upright: summary(.upright, pitch: 8, roll: 24),
            slouched: summary(.slouched, pitch: -12, roll: 23),
            sideLean: summary(.sideLean, pitch: 9, roll: -4),
            minimumSeparationDegrees: 8,
            createdAt: Date(timeIntervalSince1970: 10)
        )

        XCTAssertEqual(calibration.schemaVersion, 2)
        XCTAssertEqual(calibration.uprightRollDegrees, 24)
        XCTAssertEqual(calibration.sideLeanRollDegrees, -4)
        XCTAssertEqual(calibration.sideSeparationDegrees, 28)
        XCTAssertTrue(calibration.supportsRoll)
        XCTAssertEqual(calibration.sideSeverity(for: -4), 1, accuracy: 0.001)
        XCTAssertEqual(calibration.sideSeverity(for: 52), 1, accuracy: 0.001)
    }

    private func summary(_ pose: CalibrationPose, pitch: Double, roll: Double = 0) -> CalibrationCaptureSummary {
        CalibrationCaptureSummary(
            pose: pose,
            baselinePitchDegrees: pitch,
            baselineRollDegrees: roll,
            pitchStandardDeviationDegrees: 0.2,
            rollStandardDeviationDegrees: 0.2,
            sampleCount: 100
        )
    }

    private func sample(
        pitch degrees: Double,
        roll: Double = 0,
        timestamp: TimeInterval
    ) throws -> HeadphoneOrientationSample {
        try XCTUnwrap(HeadphoneOrientationSample(
            pitchRadians: degrees * .pi / 180,
            rollRadians: roll * .pi / 180,
            yawRadians: 0,
            timestamp: timestamp
        ))
    }
}
