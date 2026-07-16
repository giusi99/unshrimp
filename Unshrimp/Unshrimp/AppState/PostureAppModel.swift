import AppKit
import Foundation

enum CalibrationFlowState: Equatable {
    case idle
    case readyUpright
    case capturingUpright
    case readySlouched
    case capturingSlouched
    case readySideLean
    case capturingSideLean
    case success
    case failed(String)

    var isActive: Bool {
        switch self {
        case .idle: false
        default: true
        }
    }
}

enum PostureIndicator: Equatable {
    case neutral
    case green
    case yellow
    case red
}

@MainActor
final class PostureAppModel: ObservableObject {
    @Published private(set) var authorization: MotionAuthorizationState = .notDetermined
    @Published private(set) var availability: HeadphoneMotionAvailability = .unknown
    @Published private(set) var connectionState: HeadphoneConnectionState = .idle
    @Published private(set) var posture = PostureSnapshot.initial
    @Published private(set) var reminderAuthorization: ReminderAuthorizationState = .notDetermined
    @Published private(set) var calibrationFlow: CalibrationFlowState = .idle
    @Published private(set) var calibrationProgress = 0.0
    @Published private(set) var pitchDegrees = 0.0
    @Published private(set) var rollDegrees = 0.0
    @Published private(set) var yawDegrees = 0.0
    @Published private(set) var samplesPerSecond = 0.0
    @Published private(set) var totalSamples = 0
    @Published private(set) var isMonitoring = false
    @Published private(set) var isPaused: Bool
    @Published private(set) var snoozedUntil: Date?
    @Published private(set) var settings: AppSettings

    private let provider: HeadphoneMotionProviding
    private let settingsStore: SettingsStoring
    private let reminderService: ReminderServing
    private let alertSoundPlayer: AlertSoundPlaying
    private let clock: MonotonicClock
    private let pipeline: MotionProcessingPipeline
    private var uiTimer: Timer?
    private var uprightCapture: CalibrationCaptureSummary?
    private var slouchedCapture: CalibrationCaptureSummary?
    private var stabilizationUntil: TimeInterval?
    private var nextNotificationAllowedAt: TimeInterval = 0
    private var latestSampleReceivedAt: Date?
    private var samplesAtLastRateUpdate = 0
    private var lastRateUpdateAt = Date()

    init(
        provider: HeadphoneMotionProviding = CoreMotionHeadphoneProvider(),
        settingsStore: SettingsStoring = UserDefaultsSettingsStore(),
        reminderService: ReminderServing = LocalNotificationReminderService(),
        alertSoundPlayer: AlertSoundPlaying = BundledAlertSoundPlayer(),
        clock: MonotonicClock = SystemMonotonicClock(),
        startsTimer: Bool = true,
        automaticallyStartsMonitoring: Bool = true
    ) {
        self.provider = provider
        self.settingsStore = settingsStore
        self.reminderService = reminderService
        self.alertSoundPlayer = alertSoundPlayer
        self.clock = clock
        let loadedSettings = settingsStore.load()
        settings = loadedSettings
        isPaused = loadedSettings.isPaused
        pipeline = MotionProcessingPipeline(
            configuration: loadedSettings.postureConfiguration,
            calibration: loadedSettings.calibration,
            clock: clock
        )

        bindServices()
        apply(provider.status)
        connectionState = provider.connectionState
        reminderAuthorization = reminderService.authorizationState

        if startsTimer {
            startUITimer()
        }
        if automaticallyStartsMonitoring && !isPaused {
            startMonitoring()
        } else {
            updateSuspension()
        }
    }

    var indicator: PostureIndicator {
        guard isMonitoring,
              !isPaused,
              !isSnoozed,
              !calibrationFlow.isActive,
              connectionState == .connected,
              settings.calibration != nil
        else {
            return .neutral
        }

        switch posture.state {
        case .good: return .green
        case .pendingPoor: return .yellow
        case .poor: return .red
        case .suspended: return .neutral
        }
    }

    var statusTitle: String {
        if isPaused { return "Paused" }
        if isSnoozed { return "Snoozed" }
        if calibrationFlow.isActive { return "Calibrating" }
        if !isMonitoring { return "Stopped" }
        if connectionState != .connected { return connectionState.displayName }
        if settings.calibration == nil { return "Needs calibration" }
        switch posture.state {
        case .good: return "Good posture"
        case .pendingPoor: return "Drifting"
        case .poor: return "Posture reminder"
        case .suspended(let reason): return reason.rawValue.capitalized
        }
    }

    var isSnoozed: Bool {
        guard let snoozedUntil else { return false }
        return snoozedUntil > Date()
    }

    var hasCalibration: Bool {
        settings.calibration != nil
    }

    var dominantWarningCause: String? {
        switch posture.state {
        case .pendingPoor, .poor:
            return posture.dominantAxis?.displayName
        default:
            return nil
        }
    }

    /// Fraction (0...1) of the way through the `alertDelay` hold required to
    /// turn the indicator red, or `nil` when not currently pending. Distinct
    /// from `posture.driftProgress`, which reflects head-tilt angle rather
    /// than how long that tilt has been sustained.
    var reminderCountdownProgress: Double? {
        guard case .pendingPoor(let progress) = posture.state else { return nil }
        return progress
    }

    /// Seconds remaining before sustained drift turns the indicator red, or
    /// `nil` when not currently pending.
    var reminderCountdownSeconds: Double? {
        guard let reminderCountdownProgress else { return nil }
        return max(0, settings.postureConfiguration.alertDelay * (1 - reminderCountdownProgress))
    }

    /// Whether the labeled `Recalibrate…` control should be enabled. It is
    /// disabled (never an unexplained crosshair) while AirPods are
    /// disconnected or a calibration flow is already in progress.
    var canRecalibrate: Bool {
        hasCalibration && !calibrationFlow.isActive && connectionState == .connected
    }

    func startMonitoring() {
        isPaused = false
        settings.isPaused = false
        saveSettings()
        provider.startMonitoring()
        isMonitoring = provider.isMonitoring
        reminderService.requestAuthorizationIfNeeded()
        updateSuspension()
    }

    func stopMonitoring() {
        provider.stopMonitoring()
        isMonitoring = false
        updateSuspension()
    }

    func togglePause() {
        isPaused.toggle()
        settings.isPaused = isPaused
        if isPaused {
            provider.stopMonitoring()
            isMonitoring = false
        } else {
            provider.startMonitoring()
            isMonitoring = provider.isMonitoring
        }
        saveSettings()
        updateSuspension()
    }

    func snooze(minutes: Double) {
        snoozedUntil = Date().addingTimeInterval(minutes * 60)
        updateSuspension()
    }

    func resumeNow() {
        snoozedUntil = nil
        updateSuspension()
    }

    func beginCalibration() {
        uprightCapture = nil
        slouchedCapture = nil
        pipeline.cancelCapture()
        calibrationProgress = 0
        calibrationFlow = .readyUpright
        if !isMonitoring {
            provider.startMonitoring()
            isMonitoring = provider.isMonitoring
        }
        updateSuspension()
    }

    func captureCalibrationPose() {
        switch calibrationFlow {
        case .readyUpright:
            pipeline.beginCapture(.upright)
            calibrationFlow = .capturingUpright
        case .failed:
            uprightCapture = nil
            slouchedCapture = nil
            pipeline.beginCapture(.upright)
            calibrationFlow = .capturingUpright
        case .readySlouched:
            pipeline.beginCapture(.slouched)
            calibrationFlow = .capturingSlouched
        case .readySideLean:
            pipeline.beginCapture(.sideLean)
            calibrationFlow = .capturingSideLean
        default:
            break
        }
        calibrationProgress = 0
        updateSuspension()
    }

    func cancelCalibration() {
        pipeline.cancelCapture()
        uprightCapture = nil
        slouchedCapture = nil
        calibrationProgress = 0
        calibrationFlow = .idle
        updateSuspension()
    }

    func finishCalibrationFlow() {
        calibrationFlow = .idle
        updateSuspension()
    }

    func setSensitivity(_ value: Double) {
        settings.postureConfiguration.poorEntryFraction = min(max(value, 0.4), 0.8)
        settings.postureConfiguration.recoveryFraction = max(
            0.2,
            settings.postureConfiguration.poorEntryFraction - 0.2
        )
        applySettingsChange()
    }

    func setAlertDelay(_ value: Double) {
        settings.postureConfiguration.alertDelay = min(max(value, 3), 60)
        applySettingsChange()
    }

    func setCooldown(_ value: Double) {
        settings.reminderCooldown = min(max(value, 60), 30 * 60)
        saveSettings()
    }

    func setAlertSoundEnabled(_ enabled: Bool) {
        settings.playAlertSound = enabled
        saveSettings()
    }

    func setRecoveryDuration(_ value: Double) {
        settings.postureConfiguration.recoveryDuration = min(max(value, 0.5), 5)
        applySettingsChange()
    }

    func resetTuning() {
        settings.postureConfiguration = .default
        settings.reminderCooldown = AppSettings.default.reminderCooldown
        applySettingsChange()
    }

    func refreshStatus() {
        provider.refreshStatus()
        reminderService.refreshAuthorization()
    }

    func quit() {
        provider.stopMonitoring()
        NSApplication.shared.terminate(nil)
    }

    func tick() {
        let pipelineSnapshot = pipeline.drainSnapshot()
        let now = Date()

        if let sample = pipelineSnapshot.latestSample,
           pipelineSnapshot.totalSamples != totalSamples {
            pitchDegrees = sample.pitchDegrees
            rollDegrees = sample.rollDegrees
            yawDegrees = sample.yawDegrees
            totalSamples = pipelineSnapshot.totalSamples
            latestSampleReceivedAt = pipelineSnapshot.latestSampleReceivedAt
        }

        let rateElapsed = now.timeIntervalSince(lastRateUpdateAt)
        if rateElapsed >= 0.9 {
            samplesPerSecond = Double(totalSamples - samplesAtLastRateUpdate) / rateElapsed
            samplesAtLastRateUpdate = totalSamples
            lastRateUpdateAt = now
        }

        posture = pipelineSnapshot.posture
        calibrationProgress = pipelineSnapshot.captureProgress
        handleCalibrationResult(pipelineSnapshot)
        updateSuspension()
        handle(pipelineSnapshot.events)
    }

    private func bindServices() {
        provider.onSample = { [weak pipeline] sample in
            pipeline?.process(sample)
        }
        provider.onStatusChange = { [weak self] status in
            Task { @MainActor in self?.apply(status) }
        }
        provider.onConnectionChange = { [weak self] state in
            Task { @MainActor in self?.apply(state) }
        }
        reminderService.onAuthorizationChange = { [weak self] state in
            Task { @MainActor in self?.reminderAuthorization = state }
        }
    }

    private func apply(_ status: HeadphoneMotionStatus) {
        authorization = status.authorization
        availability = status.availability
    }

    private func apply(_ state: HeadphoneConnectionState) {
        connectionState = state
        if state == .connected {
            stabilizationUntil = clock.now + settings.postureConfiguration.reconnectStabilizationDuration
        } else {
            stabilizationUntil = nil
        }
        updateSuspension()
    }

    private func currentSuspension() -> PostureSuspensionReason? {
        if !isMonitoring { return .notMonitoring }
        if isPaused { return .paused }
        if isSnoozed { return .snoozed }
        if calibrationFlow.isActive { return .calibrating }
        if connectionState != .connected { return .disconnected }
        if let latestSampleReceivedAt,
           Date().timeIntervalSince(latestSampleReceivedAt) > settings.postureConfiguration.staleSampleTimeout {
            return .stale
        }
        if latestSampleReceivedAt == nil { return .stale }
        if let stabilizationUntil, clock.now < stabilizationUntil { return .stabilizing }
        if settings.calibration == nil { return .uncalibrated }
        return nil
    }

    private func updateSuspension() {
        if let snoozedUntil, snoozedUntil <= Date() {
            self.snoozedUntil = nil
        }
        pipeline.setSuspension(currentSuspension())
    }

    private func handleCalibrationResult(_ snapshot: MotionProcessingPipeline.Snapshot) {
        if let error = snapshot.captureError {
            calibrationFlow = .failed(error.localizedDescription)
            return
        }
        guard let result = snapshot.completedCapture else { return }

        switch result.pose {
        case .upright:
            uprightCapture = result
            calibrationFlow = .readySlouched
        case .slouched:
            slouchedCapture = result
            calibrationFlow = .readySideLean
        case .sideLean:
            guard let uprightCapture else {
                calibrationFlow = .failed("The upright capture is missing. Start calibration again.")
                return
            }
            guard let slouchedCapture else {
                calibrationFlow = .failed("The forward-slouch capture is missing. Start calibration again.")
                return
            }
            do {
                let calibration = try CalibrationBuilder.build(
                    upright: uprightCapture,
                    slouched: slouchedCapture,
                    sideLean: result
                )
                settings.calibration = calibration
                pipeline.setCalibration(calibration)
                saveSettings()
                calibrationFlow = .success
            } catch {
                calibrationFlow = .failed(error.localizedDescription)
            }
        }
    }

    private func handle(_ events: [PostureEvent]) {
        for event in events where event == .reminderEligible {
            guard !isPaused,
                  !isSnoozed
            else {
                continue
            }

            if settings.playAlertSound {
                alertSoundPlayer.playAlertSound()
            }

            if reminderAuthorization == .authorized,
               clock.now >= nextNotificationAllowedAt {
                reminderService.sendPostureReminder()
                nextNotificationAllowedAt = clock.now + settings.reminderCooldown
            }
        }
    }

    private func applySettingsChange() {
        pipeline.setConfiguration(settings.postureConfiguration)
        saveSettings()
    }

    private func saveSettings() {
        settingsStore.save(settings)
    }

    private func startUITimer() {
        uiTimer?.invalidate()
        uiTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        uiTimer?.tolerance = 0.03
    }
}
