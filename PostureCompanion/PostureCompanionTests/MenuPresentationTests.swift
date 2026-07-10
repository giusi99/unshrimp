import XCTest
@testable import PostureCompanion

final class MenuPresentationTests: XCTestCase {
    func testPresentationPriorityTable() {
        let cases: [(MenuPresentationInput, MenuPresentationKind)] = [
            (
                MenuPresentationInput(
                    calibrationIsActive: true,
                    isPaused: true,
                    isSnoozed: true,
                    isMonitoring: false,
                    connectionState: .disconnected,
                    hasCalibration: false,
                    canRecalibrate: false,
                    postureState: .poor
                ),
                .calibrating
            ),
            (MenuPresentationInput(isPaused: true, isSnoozed: true), .paused),
            (MenuPresentationInput(isSnoozed: true, isMonitoring: false), .snoozed),
            (MenuPresentationInput(isMonitoring: false), .stopped),
            (MenuPresentationInput(connectionState: .disconnected), .disconnected),
            (MenuPresentationInput(hasCalibration: false, canRecalibrate: false), .uncalibrated),
            (MenuPresentationInput(postureState: .good), .good),
            (MenuPresentationInput(postureState: .pendingPoor(progress: 0.3)), .drifting),
            (MenuPresentationInput(postureState: .poor), .poor)
        ]

        for (input, expectedKind) in cases {
            XCTAssertEqual(input.presentation().kind, expectedKind)
        }
    }

    func testStateCopyProgressAndDominantCause() {
        let drifting = MenuPresentationInput(
            postureState: .pendingPoor(progress: 0.4),
            driftProgress: 0.8,
            dominantCause: "Side tilt",
            reminderCountdownProgress: 0.4,
            reminderCountdownSeconds: 7.2
        ).presentation()

        XCTAssertEqual(drifting.title, "Drifting")
        XCTAssertTrue(drifting.detail.contains("Side tilt"))
        XCTAssertEqual(
            drifting.progress,
            .countdown(value: 0.4, description: "Reminder in 8 sec")
        )
        XCTAssertTrue(drifting.accessibilitySummary.contains("Drifting"))
        XCTAssertTrue(drifting.accessibilitySummary.contains("Side tilt"))
    }

    func testContextualActionVisibility() {
        let active = MenuPresentationInput(postureState: .good).presentation()
        XCTAssertEqual(active.quickActions, [.pause, .snooze])
        XCTAssertTrue(active.secondaryActions.contains(.recalibrate))

        let paused = MenuPresentationInput(isPaused: true).presentation()
        XCTAssertEqual(paused.primaryAction, .resume)
        XCTAssertTrue(paused.quickActions.isEmpty)

        let disconnected = MenuPresentationInput(
            connectionState: .disconnected,
            canRecalibrate: false
        ).presentation()
        XCTAssertFalse(disconnected.secondaryActions.contains(.recalibrate))
        XCTAssertTrue(disconnected.quickActions.isEmpty)
    }

    func testCalibrationReturnUsesCurrentState() {
        var input = MenuPresentationInput(calibrationIsActive: true, postureState: .good)
        XCTAssertEqual(input.presentation().kind, .calibrating)

        input.calibrationIsActive = false
        XCTAssertEqual(input.presentation().kind, .good)
    }

    func testMotionAuthorizationOverridesGenericConnectionGuidance() {
        let presentation = MenuPresentationInput(
            connectionState: .disconnected,
            authorization: .denied
        ).presentation()

        XCTAssertEqual(presentation.kind, .disconnected)
        XCTAssertTrue(presentation.detail.contains("Motion & Fitness"))
    }

    func testEveryIconActionHasSemanticMetadata() {
        for action in MenuAction.allCases {
            XCTAssertFalse(action.title.isEmpty)
            XCTAssertFalse(action.systemImage.isEmpty)
            XCTAssertEqual(action.accessibilityLabel, action.title)
        }
    }

    func testSensitivityPresetClassificationAndValues() {
        XCTAssertEqual(SensitivityPreset.classify(0.45), .responsive)
        XCTAssertEqual(SensitivityPreset.classify(0.55), .balanced)
        XCTAssertEqual(SensitivityPreset.classify(0.75), .relaxed)
        XCTAssertEqual(SensitivityPreset.balanced.value, PostureConfiguration.default.poorEntryFraction)
    }

    func testReduceMotionPolicy() {
        XCTAssertTrue(MenuMotionPolicy.allowsSpatialTransitions(reduceMotion: false))
        XCTAssertFalse(MenuMotionPolicy.allowsSpatialTransitions(reduceMotion: true))
    }
}
