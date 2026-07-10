import XCTest
@testable import PostureCompanion

private final class AppModelClock: MonotonicClock {
    var now: TimeInterval = 0
}

private final class MockMotionProvider: HeadphoneMotionProviding {
    var onSample: ((HeadphoneOrientationSample) -> Void)?
    var onStatusChange: ((HeadphoneMotionStatus) -> Void)?
    var onConnectionChange: ((HeadphoneConnectionState) -> Void)?

    var status = HeadphoneMotionStatus(
        authorization: .authorized,
        availability: .available
    )
    var connectionState: HeadphoneConnectionState = .connected
    var isMonitoring = false
    private(set) var startCount = 0
    private(set) var stopCount = 0

    func refreshStatus() {
        onStatusChange?(status)
        onConnectionChange?(connectionState)
    }

    func startMonitoring() {
        startCount += 1
        isMonitoring = true
    }

    func stopMonitoring() {
        stopCount += 1
        isMonitoring = false
    }

    func emit(
        pitch: Double,
        roll: Double = 0,
        yaw: Double = 0,
        timestamp: TimeInterval
    ) throws {
        let sample = try XCTUnwrap(
            HeadphoneOrientationSample(
                pitchRadians: pitch * .pi / 180,
                rollRadians: roll * .pi / 180,
                yawRadians: yaw * .pi / 180,
                timestamp: timestamp
            )
        )
        onSample?(sample)
    }

    func connect(_ state: HeadphoneConnectionState) {
        connectionState = state
        onConnectionChange?(state)
    }
}

private final class MockSettingsStore: SettingsStoring {
    var value: AppSettings
    private(set) var saveCount = 0

    init(_ value: AppSettings) {
        self.value = value
    }

    func load() -> AppSettings { value }

    func save(_ settings: AppSettings) {
        value = settings
        saveCount += 1
    }

    func reset() {
        value = .default
    }
}

private final class MockReminderService: ReminderServing {
    var authorizationState: ReminderAuthorizationState
    var onAuthorizationChange: ((ReminderAuthorizationState) -> Void)?
    private(set) var authorizationRequestCount = 0
    private(set) var reminderCount = 0

    init(authorizationState: ReminderAuthorizationState = .authorized) {
        self.authorizationState = authorizationState
    }

    func refreshAuthorization() {
        onAuthorizationChange?(authorizationState)
    }

    func requestAuthorizationIfNeeded() {
        authorizationRequestCount += 1
    }

    func sendPostureReminder() {
        reminderCount += 1
    }
}

private final class MockAlertSoundPlayer: AlertSoundPlaying {
    private(set) var playCount = 0

    func playAlertSound() {
        playCount += 1
    }
}

@MainActor
final class PostureAppModelTests: XCTestCase {
    private let calibration = PostureCalibration(
        uprightPitchDegrees: 5,
        slouchedPitchDegrees: -25,
        createdAt: Date(timeIntervalSince1970: 0)
    )
    private let rollCalibration = PostureCalibration(
        uprightPitchDegrees: 5,
        slouchedPitchDegrees: -25,
        uprightRollDegrees: 20,
        sideLeanRollDegrees: -10,
        createdAt: Date(timeIntervalSince1970: 0)
    )

    func testLaunchStartsMonitoringAndCoalescesSamplesIntoGreenStatus() throws {
        let context = makeContext()
        let model = context.model

        XCTAssertTrue(model.isMonitoring)
        XCTAssertEqual(context.provider.startCount, 1)
        XCTAssertEqual(context.reminders.authorizationRequestCount, 1)

        try context.provider.emit(pitch: 5, timestamp: 0.1)
        model.tick()
        XCTAssertEqual(model.totalSamples, 1)
        try context.provider.emit(pitch: 5, timestamp: 0.2)
        model.tick()

        XCTAssertEqual(model.indicator, .green)
        XCTAssertEqual(model.posture.state, .good)
    }

    func testSustainedPoorPostureTurnsRedAndSendsOneReminder() throws {
        let context = makeContext(alertDelay: 1)
        prime(context, pitch: 5)

        try context.provider.emit(pitch: -25, timestamp: 1)
        context.model.tick()
        XCTAssertEqual(context.model.indicator, .yellow)
        XCTAssertEqual(try XCTUnwrap(context.model.reminderCountdownProgress), 0, accuracy: 0.001)
        XCTAssertEqual(try XCTUnwrap(context.model.reminderCountdownSeconds), 1, accuracy: 0.001)

        context.clock.now = 1.1
        try context.provider.emit(pitch: -25, timestamp: 2)
        context.model.tick()

        XCTAssertEqual(context.model.indicator, .red)
        XCTAssertEqual(context.reminders.reminderCount, 1)
        XCTAssertEqual(context.soundPlayer.playCount, 1)
        XCTAssertNil(context.model.reminderCountdownProgress, "The countdown only applies while pending; once red it should be gone.")
        XCTAssertNil(context.model.reminderCountdownSeconds)

        try context.provider.emit(pitch: -25, timestamp: 3)
        context.model.tick()
        XCTAssertEqual(context.reminders.reminderCount, 1)
    }

    func testSustainedSideLeanUsesSharedReminderSoundAndDominantCause() throws {
        let context = makeContext(alertDelay: 1, calibration: rollCalibration)
        prime(context, pitch: 5, roll: 20)

        try context.provider.emit(pitch: 5, roll: 50, timestamp: 1)
        context.model.tick()
        XCTAssertEqual(context.model.indicator, .yellow)
        XCTAssertEqual(context.model.dominantWarningCause, "Side tilt")

        context.clock.now = 1.1
        try context.provider.emit(pitch: 5, roll: 50, timestamp: 2)
        context.model.tick()

        XCTAssertEqual(context.model.indicator, .red)
        XCTAssertEqual(context.model.dominantWarningCause, "Side tilt")
        XCTAssertEqual(context.reminders.reminderCount, 1)
        XCTAssertEqual(context.soundPlayer.playCount, 1)
    }

    func testDominantCauseChangesDuringMixedWarning() throws {
        let context = makeContext(alertDelay: 5, calibration: rollCalibration)
        prime(context, pitch: 5, roll: 20)

        try context.provider.emit(pitch: -20, roll: 23, timestamp: 1)
        context.model.tick()
        XCTAssertEqual(context.model.indicator, .yellow)
        XCTAssertEqual(context.model.dominantWarningCause, "Forward tilt")

        try context.provider.emit(pitch: -1, roll: -7, timestamp: 2)
        context.model.tick()
        XCTAssertEqual(context.model.indicator, .yellow)
        XCTAssertEqual(context.model.dominantWarningCause, "Side tilt")
    }

    func testSensitivitySettingAppliesToSideLeanWarnings() throws {
        let context = makeContext(alertDelay: 1, calibration: rollCalibration)
        prime(context, pitch: 5, roll: 20)

        try context.provider.emit(pitch: 5, roll: 38, timestamp: 1)
        context.model.tick()
        XCTAssertEqual(context.model.indicator, .yellow, "Default balanced sensitivity should catch 60% side severity.")

        try context.provider.emit(pitch: 5, roll: 20, timestamp: 2)
        context.model.tick()
        context.model.setSensitivity(0.7)
        try context.provider.emit(pitch: 5, roll: 38, timestamp: 3)
        context.model.tick()

        XCTAssertEqual(context.model.indicator, .green, "The same side lean should be accepted after relaxing the shared sensitivity.")
    }

    func testReminderCountdownResetsWhenDriftRecoversBeforeAlertDelay() throws {
        let context = makeContext(alertDelay: 10)
        prime(context, pitch: 5)

        try context.provider.emit(pitch: -25, timestamp: 1)
        context.model.tick()
        XCTAssertEqual(context.model.indicator, .yellow)
        XCTAssertNotNil(context.model.reminderCountdownProgress)

        // Drifting back above the recovery threshold before the alert delay
        // elapses must cancel the countdown, not just pause it.
        try context.provider.emit(pitch: 5, timestamp: 2)
        context.model.tick()
        XCTAssertEqual(context.model.indicator, .green)
        XCTAssertNil(context.model.reminderCountdownProgress)

        try context.provider.emit(pitch: -25, timestamp: 3)
        context.model.tick()
        XCTAssertEqual(context.model.indicator, .yellow)
        XCTAssertEqual(try XCTUnwrap(context.model.reminderCountdownProgress), 0, accuracy: 0.001, "A fresh pending cycle must restart the countdown from zero.")
    }

    func testReminderCooldownSuppressesASecondPoorCycle() throws {
        let context = makeContext(alertDelay: 1, cooldown: 10)
        prime(context, pitch: 5)
        triggerPoor(context, timestamp: 1)
        XCTAssertEqual(context.reminders.reminderCount, 1)

        context.clock.now = 2
        try context.provider.emit(pitch: 5, timestamp: 3)
        context.model.tick()
        context.clock.now = 3
        try context.provider.emit(pitch: -25, timestamp: 4)
        context.model.tick()
        context.clock.now = 4.1
        try context.provider.emit(pitch: -25, timestamp: 5)
        context.model.tick()

        XCTAssertEqual(context.model.indicator, .red)
        XCTAssertEqual(context.reminders.reminderCount, 1)
        XCTAssertEqual(
            context.soundPlayer.playCount,
            2,
            "Every fresh red transition should play sound even while notifications are cooling down."
        )
    }

    func testPauseSnoozeAndDisconnectProduceNeutralUnknownState() async throws {
        let context = makeContext()
        prime(context, pitch: 5)
        XCTAssertEqual(context.model.indicator, .green)

        context.model.togglePause()
        XCTAssertEqual(context.model.indicator, .neutral)
        XCTAssertTrue(context.model.isPaused)
        XCTAssertFalse(context.model.isMonitoring)

        context.model.togglePause()
        try context.provider.emit(pitch: 5, timestamp: 1)
        context.model.tick()
        try context.provider.emit(pitch: 5, timestamp: 2)
        context.model.tick()
        context.model.snooze(minutes: 10)
        XCTAssertEqual(context.model.indicator, .neutral)
        XCTAssertTrue(context.model.isSnoozed)

        context.model.resumeNow()
        context.provider.connect(.disconnected)
        await Task.yield()
        XCTAssertEqual(context.model.connectionState, .disconnected)
        XCTAssertEqual(context.model.indicator, .neutral)
    }

    func testDeniedNotificationsLeaveRedMenuBarFallback() throws {
        let context = makeContext(alertDelay: 1, reminderAuthorization: .denied)
        prime(context, pitch: 5)
        triggerPoor(context, timestamp: 1)

        XCTAssertEqual(context.model.indicator, .red)
        XCTAssertEqual(context.reminders.reminderCount, 0)
        XCTAssertEqual(context.soundPlayer.playCount, 1, "The local sound must not depend on notification permission.")
    }

    func testDisabledAlertSoundKeepsAuthorizedNotificationAndPersists() throws {
        let context = makeContext(alertDelay: 1, playAlertSound: false)
        prime(context, pitch: 5)
        triggerPoor(context, timestamp: 1)

        XCTAssertEqual(context.model.indicator, .red)
        XCTAssertEqual(context.reminders.reminderCount, 1)
        XCTAssertEqual(context.soundPlayer.playCount, 0)

        context.model.setAlertSoundEnabled(true)
        XCTAssertTrue(context.store.value.playAlertSound)
    }

    func testPitchOnlyCalibrationIgnoresRollUntilUpgraded() throws {
        let context = makeContext(alertDelay: 1, calibration: calibration)
        prime(context, pitch: 5, roll: 0)

        try context.provider.emit(pitch: 5, roll: 80, timestamp: 1)
        context.model.tick()

        XCTAssertEqual(context.model.indicator, .green)
        XCTAssertNil(context.model.dominantWarningCause)
    }

    func testThreePoseCalibrationUpgradesAndAtomicallySavesRoll() throws {
        let context = makeContext(calibration: calibration)
        let previous = try XCTUnwrap(context.model.settings.calibration)

        context.model.beginCalibration()
        XCTAssertEqual(context.model.calibrationFlow, .readyUpright)

        context.model.captureCalibrationPose()
        emitStableCapture(context, pitch: 8, roll: 24, startingAt: 10)
        XCTAssertEqual(context.model.calibrationFlow, .readySlouched)
        XCTAssertEqual(context.store.value.calibration, previous)

        context.model.captureCalibrationPose()
        emitStableCapture(context, pitch: -12, roll: 23, startingAt: 20)
        XCTAssertEqual(context.model.calibrationFlow, .readySideLean)
        XCTAssertEqual(context.store.value.calibration, previous)

        context.model.captureCalibrationPose()
        emitStableCapture(context, pitch: 8, roll: -4, startingAt: 30)

        let upgraded = try XCTUnwrap(context.model.settings.calibration)
        XCTAssertEqual(context.model.calibrationFlow, .success)
        XCTAssertEqual(upgraded.uprightPitchDegrees, 8, accuracy: 0.1)
        XCTAssertEqual(upgraded.slouchedPitchDegrees, -12, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(upgraded.uprightRollDegrees), 24, accuracy: 0.1)
        XCTAssertEqual(try XCTUnwrap(upgraded.sideLeanRollDegrees), -4, accuracy: 0.1)
        XCTAssertTrue(upgraded.supportsRoll)
        XCTAssertEqual(context.store.value.calibration, upgraded)
    }

    func testCancelledThreePoseCalibrationPreservesExistingCalibrationAtEachStep() throws {
        for cancelAfterStep in 0...2 {
            let context = makeContext(calibration: rollCalibration)
            let previous = try XCTUnwrap(context.model.settings.calibration)

            context.model.beginCalibration()
            if cancelAfterStep >= 1 {
                context.model.captureCalibrationPose()
                emitStableCapture(context, pitch: 8, roll: 24, startingAt: 10)
            }
            if cancelAfterStep >= 2 {
                context.model.captureCalibrationPose()
                emitStableCapture(context, pitch: -12, roll: 24, startingAt: 20)
            }

            context.model.cancelCalibration()

            XCTAssertEqual(context.model.calibrationFlow, .idle)
            XCTAssertEqual(context.model.settings.calibration, previous)
            XCTAssertEqual(context.store.value.calibration, previous)
        }
    }

    func testFailedSideLeanCalibrationPreservesExistingCalibration() throws {
        let context = makeContext(calibration: rollCalibration)
        let previous = try XCTUnwrap(context.model.settings.calibration)

        context.model.beginCalibration()
        context.model.captureCalibrationPose()
        emitStableCapture(context, pitch: 8, roll: 24, startingAt: 10)
        context.model.captureCalibrationPose()
        emitStableCapture(context, pitch: -12, roll: 24, startingAt: 20)
        context.model.captureCalibrationPose()
        emitStableCapture(context, pitch: 8, roll: 27, startingAt: 30)

        guard case .failed(let message) = context.model.calibrationFlow else {
            return XCTFail("Expected failed calibration, got \(context.model.calibrationFlow)")
        }
        XCTAssertTrue(message.contains("side-lean"))
        XCTAssertEqual(context.model.settings.calibration, previous)
        XCTAssertEqual(context.store.value.calibration, previous)
    }

    func testDisconnectedDuringCalibrationPreservesExistingCalibration() async throws {
        let context = makeContext(calibration: rollCalibration)
        let previous = try XCTUnwrap(context.model.settings.calibration)

        context.model.beginCalibration()
        context.model.captureCalibrationPose()
        emitStableCapture(context, pitch: 8, roll: 24, startingAt: 10)
        XCTAssertEqual(context.model.calibrationFlow, .readySlouched)

        context.provider.connect(.disconnected)
        await Task.yield()
        context.model.cancelCalibration()

        XCTAssertEqual(context.model.connectionState, .disconnected)
        XCTAssertEqual(context.model.settings.calibration, previous)
        XCTAssertEqual(context.store.value.calibration, previous)
    }

    func testSettingsPersistForRelaunch() {
        let context = makeContext(cooldown: 12 * 60)
        context.model.setAlertDelay(27)
        context.model.setSensitivity(0.7)
        context.model.togglePause()

        let relaunched = PostureAppModel(
            provider: MockMotionProvider(),
            settingsStore: context.store,
            reminderService: MockReminderService(),
            clock: AppModelClock(),
            startsTimer: false,
            automaticallyStartsMonitoring: true
        )

        XCTAssertEqual(relaunched.settings.postureConfiguration.alertDelay, 27)
        XCTAssertEqual(relaunched.settings.postureConfiguration.poorEntryFraction, 0.7)
        XCTAssertTrue(relaunched.isPaused)
        XCTAssertFalse(relaunched.isMonitoring)
        XCTAssertEqual(relaunched.settings.calibration, calibration)
        XCTAssertEqual(relaunched.settings.reminderCooldown, 12 * 60)
        XCTAssertTrue(relaunched.settings.playAlertSound)
    }

    func testNamedSensitivityPresetPersistsWithoutMutatingCustomValueOnRead() {
        let context = makeContext()
        context.model.setSensitivity(0.62)
        let saveCountAfterCustomValue = context.store.saveCount

        XCTAssertEqual(context.model.sensitivityPreset, .balanced)
        XCTAssertEqual(context.model.settings.postureConfiguration.poorEntryFraction, 0.62)
        XCTAssertEqual(context.store.saveCount, saveCountAfterCustomValue)

        context.model.setSensitivityPreset(.responsive)

        XCTAssertEqual(
            context.model.settings.postureConfiguration.poorEntryFraction,
            SensitivityPreset.responsive.value
        )
        XCTAssertEqual(
            context.store.value.postureConfiguration.poorEntryFraction,
            SensitivityPreset.responsive.value
        )
        XCTAssertGreaterThan(context.store.saveCount, saveCountAfterCustomValue)
    }

    func testResetTuningRestoresDefaultsAndPreservesCalibrationAndSoundChoice() {
        let context = makeContext(playAlertSound: false)
        context.model.setSensitivityPreset(.relaxed)
        context.model.setAlertDelay(42)
        context.model.setCooldown(4 * 60)
        context.model.setRecoveryDuration(4)

        context.model.resetTuning()

        XCTAssertEqual(context.model.settings.postureConfiguration, .default)
        XCTAssertEqual(context.model.settings.reminderCooldown, AppSettings.default.reminderCooldown)
        XCTAssertEqual(context.model.settings.calibration, calibration)
        XCTAssertFalse(context.model.settings.playAlertSound)
        XCTAssertEqual(context.store.value, context.model.settings)
    }

    func testRecalibrationActionAvailabilityAcrossStates() async throws {
        let context = makeContext()
        XCTAssertTrue(context.model.hasCalibration)
        XCTAssertTrue(context.model.canRecalibrate)

        context.provider.connect(.disconnected)
        await Task.yield()
        XCTAssertTrue(context.model.hasCalibration, "Disconnecting must not discard the existing calibration.")
        XCTAssertFalse(context.model.canRecalibrate, "Recalibration must be unavailable while disconnected.")

        context.provider.connect(.connected)
        await Task.yield()
        XCTAssertTrue(context.model.canRecalibrate)

        context.model.beginCalibration()
        XCTAssertFalse(context.model.canRecalibrate, "Recalibration must be unavailable while a flow is already active.")

        context.model.cancelCalibration()
        XCTAssertTrue(context.model.canRecalibrate)
    }

    func testRecalibrationActionUnavailableWithoutAnExistingCalibration() {
        let config = PostureConfiguration.default
        let settings = AppSettings(calibration: nil, postureConfiguration: config, isPaused: false, reminderCooldown: 600)
        let model = PostureAppModel(
            provider: MockMotionProvider(),
            settingsStore: MockSettingsStore(settings),
            reminderService: MockReminderService(),
            clock: AppModelClock(),
            startsTimer: false,
            automaticallyStartsMonitoring: true
        )

        XCTAssertFalse(model.hasCalibration)
        XCTAssertFalse(model.canRecalibrate)
    }

    private typealias Context = (
        model: PostureAppModel,
        provider: MockMotionProvider,
        store: MockSettingsStore,
        reminders: MockReminderService,
        soundPlayer: MockAlertSoundPlayer,
        clock: AppModelClock
    )

    private func makeContext(
        alertDelay: TimeInterval = 2,
        cooldown: TimeInterval = 10,
        reminderAuthorization: ReminderAuthorizationState = .authorized,
        playAlertSound: Bool = true,
        calibration: PostureCalibration? = nil
    ) -> Context {
        var config = PostureConfiguration.default
        config.smoothingTimeConstant = 0
        config.alertDelay = alertDelay
        config.recoveryDuration = 0
        config.reconnectStabilizationDuration = 0
        let settings = AppSettings(
            calibration: calibration ?? self.calibration,
            postureConfiguration: config,
            isPaused: false,
            reminderCooldown: cooldown,
            playAlertSound: playAlertSound
        )
        let provider = MockMotionProvider()
        let store = MockSettingsStore(settings)
        let reminders = MockReminderService(authorizationState: reminderAuthorization)
        let soundPlayer = MockAlertSoundPlayer()
        let clock = AppModelClock()
        let model = PostureAppModel(
            provider: provider,
            settingsStore: store,
            reminderService: reminders,
            alertSoundPlayer: soundPlayer,
            clock: clock,
            startsTimer: false,
            automaticallyStartsMonitoring: true
        )
        return (model, provider, store, reminders, soundPlayer, clock)
    }

    private func prime(_ context: Context, pitch: Double, roll: Double = 0) {
        XCTAssertNoThrow(try context.provider.emit(pitch: pitch, roll: roll, timestamp: 0.1))
        context.model.tick()
        XCTAssertNoThrow(try context.provider.emit(pitch: pitch, roll: roll, timestamp: 0.2))
        context.model.tick()
    }

    private func triggerPoor(_ context: Context, timestamp: TimeInterval) {
        XCTAssertNoThrow(try context.provider.emit(pitch: -25, timestamp: timestamp))
        context.model.tick()
        context.clock.now += context.model.settings.postureConfiguration.alertDelay + 0.1
        XCTAssertNoThrow(try context.provider.emit(pitch: -25, timestamp: timestamp + 1))
        context.model.tick()
    }

    private func emitStableCapture(
        _ context: Context,
        pitch: Double,
        roll: Double,
        startingAt start: TimeInterval
    ) {
        for index in 0...30 {
            XCTAssertNoThrow(try context.provider.emit(
                pitch: pitch + (index.isMultiple(of: 2) ? 0.05 : -0.05),
                roll: roll + (index.isMultiple(of: 2) ? 0.05 : -0.05),
                timestamp: start + Double(index) / 10
            ))
        }
        context.model.tick()
    }
}
