import XCTest
@testable import PostureCompanion

final class MotionTypesTests: XCTestCase {
    func testConvertsRadiansToDegrees() throws {
        let sample = try XCTUnwrap(
            HeadphoneOrientationSample(
                pitchRadians: .pi / 2,
                rollRadians: -.pi / 4,
                yawRadians: .pi,
                timestamp: 12.5
            )
        )

        XCTAssertEqual(sample.pitchDegrees, 90, accuracy: 0.0001)
        XCTAssertEqual(sample.rollDegrees, -45, accuracy: 0.0001)
        XCTAssertEqual(sample.yawDegrees, 180, accuracy: 0.0001)
        XCTAssertEqual(sample.timestamp, 12.5)
    }

    func testRejectsNonFiniteValues() {
        XCTAssertNil(
            HeadphoneOrientationSample(
                pitchRadians: .nan,
                rollRadians: 0,
                yawRadians: 0,
                timestamp: 1
            )
        )
        XCTAssertNil(
            HeadphoneOrientationSample(
                pitchRadians: 0,
                rollRadians: .infinity,
                yawRadians: 0,
                timestamp: 1
            )
        )
    }

    func testRejectsAnglesOutsideAttitudeRange() {
        XCTAssertNil(
            HeadphoneOrientationSample(
                pitchRadians: .pi + 0.01,
                rollRadians: 0,
                yawRadians: 0,
                timestamp: 1
            )
        )
    }
}
