import Foundation

enum MenuPresentationKind: String, Equatable, CaseIterable {
    case calibrating
    case paused
    case snoozed
    case stopped
    case disconnected
    case uncalibrated
    case good
    case drifting
    case poor
    case unavailable
}

enum MenuAction: String, CaseIterable, Equatable, Identifiable {
    case pause
    case resume
    case snooze
    case resumeNow
    case startCalibration
    case recalibrate
    case diagnostics
    case quit

    var id: String { rawValue }

    var title: String {
        switch self {
        case .pause: "Pause"
        case .resume: "Resume"
        case .snooze: "Snooze 10 min"
        case .resumeNow: "Resume now"
        case .startCalibration: "Start calibration"
        case .recalibrate: "Recalibrate…"
        case .diagnostics: "Diagnostics"
        case .quit: "Quit unshrimp"
        }
    }

    var systemImage: String {
        switch self {
        case .pause: "pause.fill"
        case .resume: "play.fill"
        case .snooze: "moon.zzz.fill"
        case .resumeNow: "arrow.clockwise"
        case .startCalibration: "figure.seated.side"
        case .recalibrate: "arrow.triangle.2.circlepath"
        case .diagnostics: "waveform.path.ecg"
        case .quit: "power"
        }
    }

    var accessibilityLabel: String { title }
}

enum MenuPresentationProgress: Equatable {
    case drift(value: Double, description: String)
    case countdown(value: Double, description: String)

    var value: Double {
        switch self {
        case .drift(let value, _), .countdown(let value, _): value
        }
    }

    var description: String {
        switch self {
        case .drift(_, let description), .countdown(_, let description): description
        }
    }
}

struct MenuPresentation: Equatable {
    let kind: MenuPresentationKind
    let title: String
    let detail: String
    let indicator: PostureIndicator
    let progress: MenuPresentationProgress?
    let primaryAction: MenuAction?
    let quickActions: [MenuAction]
    let secondaryActions: [MenuAction]

    var accessibilitySummary: String {
        "\(Brand.displayName): \(title). \(detail)"
    }
}

struct MenuPresentationInput: Equatable {
    var calibrationIsActive = false
    var isPaused = false
    var isSnoozed = false
    var isMonitoring = true
    var connectionState: HeadphoneConnectionState = .connected
    var hasCalibration = true
    var canRecalibrate = true
    var authorization: MotionAuthorizationState = .authorized
    var postureState: PostureState = .good
    var driftProgress: Double?
    var dominantCause: String?
    var reminderCountdownProgress: Double?
    var reminderCountdownSeconds: Double?
    var snoozedUntilDescription: String?

    func presentation() -> MenuPresentation {
        if calibrationIsActive {
            return make(
                kind: .calibrating,
                title: "Calibrating",
                detail: "Follow the current pose instructions.",
                indicator: .neutral
            )
        }
        if isPaused {
            return make(
                kind: .paused,
                title: "Monitoring paused",
                detail: "Resume when you want posture checks again.",
                indicator: .neutral,
                primaryAction: .resume
            )
        }
        if isSnoozed {
            let detail = snoozedUntilDescription.map { "Snoozed until \($0)." }
                ?? "Posture checks are temporarily snoozed."
            return make(
                kind: .snoozed,
                title: "Taking a break",
                detail: detail,
                indicator: .neutral,
                primaryAction: .resumeNow
            )
        }
        if !isMonitoring {
            return make(
                kind: .stopped,
                title: "Monitoring stopped",
                detail: "Resume to reconnect and continue posture checks.",
                indicator: .neutral,
                primaryAction: .resume
            )
        }
        if connectionState != .connected {
            return make(
                kind: .disconnected,
                title: connectionState.displayName,
                detail: connectionDetail,
                indicator: .neutral
            )
        }
        if !hasCalibration {
            return make(
                kind: .uncalibrated,
                title: "Make it yours",
                detail: "Teach unshrimp your upright, forward, and side-lean positions.",
                indicator: .neutral,
                primaryAction: .startCalibration
            )
        }

        switch postureState {
        case .good:
            return make(
                kind: .good,
                title: "Looking good",
                detail: "Your head is within your calibrated range.",
                indicator: .green,
                progress: driftProgressValue,
                quickActions: [.pause, .snooze]
            )
        case .pendingPoor:
            let cause = dominantCause ?? "Head tilt"
            return make(
                kind: .drifting,
                title: "Drifting",
                detail: "\(cause) is outside your comfortable range. Ease back toward upright.",
                indicator: .yellow,
                progress: countdownProgress ?? driftProgressValue,
                quickActions: [.pause, .snooze]
            )
        case .poor:
            let cause = dominantCause ?? "Head tilt"
            return make(
                kind: .poor,
                title: "Posture reminder",
                detail: "\(cause) stayed outside your range. Find a comfortable upright position.",
                indicator: .red,
                progress: driftProgressValue,
                quickActions: [.pause, .snooze]
            )
        case .suspended(let reason):
            return make(
                kind: .unavailable,
                title: suspensionTitle(reason),
                detail: "Posture classification will resume when motion data is ready.",
                indicator: .neutral
            )
        }
    }

    private var connectionDetail: String {
        if authorization == .denied || authorization == .restricted {
            return "Allow Motion & Fitness access in System Settings."
        }
        switch connectionState {
        case .connecting:
            return "Looking for compatible headphones…"
        case .failed(let message):
            return message
        default:
            return "Put compatible AirPods or Beats in your ears."
        }
    }

    private var driftProgressValue: MenuPresentationProgress? {
        guard let driftProgress else { return nil }
        let value = Self.clamp(driftProgress)
        return .drift(value: value, description: "\(Int((value * 100).rounded()))% drift")
    }

    private var countdownProgress: MenuPresentationProgress? {
        guard let reminderCountdownProgress, let reminderCountdownSeconds else { return nil }
        let progress = Self.clamp(reminderCountdownProgress)
        return .countdown(
            value: progress,
            description: "Reminder in \(Self.countdownDescription(reminderCountdownSeconds))"
        )
    }

    private func make(
        kind: MenuPresentationKind,
        title: String,
        detail: String,
        indicator: PostureIndicator,
        progress: MenuPresentationProgress? = nil,
        primaryAction: MenuAction? = nil,
        quickActions: [MenuAction] = []
    ) -> MenuPresentation {
        var secondaryActions: [MenuAction] = []
        if canRecalibrate && !calibrationIsActive {
            secondaryActions.append(.recalibrate)
        }
        secondaryActions.append(contentsOf: [.diagnostics, .quit])
        return MenuPresentation(
            kind: kind,
            title: title,
            detail: detail,
            indicator: indicator,
            progress: progress,
            primaryAction: primaryAction,
            quickActions: quickActions,
            secondaryActions: secondaryActions
        )
    }

    private func suspensionTitle(_ reason: PostureSuspensionReason) -> String {
        switch reason {
        case .stabilizing: "Settling in"
        case .stale: "Waiting for motion"
        default: reason.rawValue.capitalized
        }
    }

    static func countdownDescription(_ seconds: Double) -> String {
        "\(max(1, Int(seconds.rounded(.up)))) sec"
    }

    private static func clamp(_ value: Double) -> Double {
        min(max(value, 0), 1)
    }
}

enum SensitivityPreset: String, CaseIterable, Identifiable {
    case responsive = "Responsive"
    case balanced = "Balanced"
    case relaxed = "Relaxed"

    var id: String { rawValue }

    var value: Double {
        switch self {
        case .responsive: 0.45
        case .balanced: PostureConfiguration.default.poorEntryFraction
        case .relaxed: 0.70
        }
    }

    static func classify(_ value: Double) -> SensitivityPreset {
        switch value {
        case ..<0.5: .responsive
        case 0.5..<0.7: .balanced
        default: .relaxed
        }
    }
}

enum MenuMotionPolicy {
    static func allowsSpatialTransitions(reduceMotion: Bool) -> Bool {
        !reduceMotion
    }
}

@MainActor
extension PostureAppModel {
    var menuPresentation: MenuPresentation {
        MenuPresentationInput(
            calibrationIsActive: calibrationFlow.isActive,
            isPaused: isPaused,
            isSnoozed: isSnoozed,
            isMonitoring: isMonitoring,
            connectionState: connectionState,
            hasCalibration: hasCalibration,
            canRecalibrate: canRecalibrate,
            authorization: authorization,
            postureState: posture.state,
            driftProgress: posture.driftProgress,
            dominantCause: dominantWarningCause,
            reminderCountdownProgress: reminderCountdownProgress,
            reminderCountdownSeconds: reminderCountdownSeconds,
            snoozedUntilDescription: snoozedUntil?.formatted(date: .omitted, time: .shortened)
        ).presentation()
    }

    var sensitivityPreset: SensitivityPreset {
        SensitivityPreset.classify(settings.postureConfiguration.poorEntryFraction)
    }

    func setSensitivityPreset(_ preset: SensitivityPreset) {
        setSensitivity(preset.value)
    }
}
