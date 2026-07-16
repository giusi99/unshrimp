import AppKit
import SwiftUI

enum PostureIndicatorStyle {
    static func color(for indicator: PostureIndicator) -> Color {
        switch indicator {
        case .neutral: .secondary
        case .green: .green
        case .yellow: .yellow
        case .red: .red
        }
    }
}

struct PostureMenuView: View {
    @ObservedObject var model: PostureAppModel
    let windowPresenter: AuxiliaryWindowPresenter
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var presentation: MenuPresentation { model.menuPresentation }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            brandRow

            if model.calibrationFlow.isActive {
                calibrationCard
                    .transition(contentTransition)
            } else {
                statusCard
                    .id(presentation.kind)
                    .transition(contentTransition)
                contextualActions
            }
        }
        .padding(16)
        .frame(width: 330)
        .frame(maxHeight: .infinity, alignment: .top)
        .animation(stateAnimation, value: presentation.kind)
        .animation(progressAnimation, value: presentation.progress?.value)
    }

    private var brandRow: some View {
        HStack(spacing: 10) {
            Text(Brand.displayName)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)

            Spacer()

            Button {
                windowPresenter.showSettings()
            } label: {
                Label("Settings", systemImage: "gearshape")
                    .labelStyle(.iconOnly)
            }
            .buttonStyle(.borderless)
            .help("Settings")
            .accessibilityLabel("Settings")

            Menu {
                ForEach(presentation.secondaryActions) { action in
                    if action == .quit {
                        Divider()
                    }
                    Button {
                        perform(action)
                    } label: {
                        Label(action.title, systemImage: action.systemImage)
                    }
                    .accessibilityLabel(action.accessibilityLabel)
                }
            } label: {
                Label("More", systemImage: "ellipsis.circle")
                    .labelStyle(.iconOnly)
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .help("More actions")
            .accessibilityLabel("More actions")
        }
        .controlSize(.small)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                Image(nsImage: ShrimpMenuBarIconRenderer.image(for: presentation.indicator))
                    .resizable()
                    .interpolation(.high)
                    .frame(width: 52, height: 52)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 4) {
                    Text(presentation.title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(PostureIndicatorStyle.color(for: presentation.indicator))
                    Text(presentation.detail)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 0)
            }

            if let progress = presentation.progress {
                progressView(progress)
            }

            if let primaryAction = presentation.primaryAction {
                Button {
                    perform(primaryAction)
                } label: {
                    Label(primaryAction.title, systemImage: primaryAction.systemImage)
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.large)
                .accessibilityLabel(primaryAction.accessibilityLabel)
            }
        }
        .padding(16)
        .background(cardBackground)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(presentation.accessibilitySummary)
    }

    private func progressView(_ progress: MenuPresentationProgress) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(progressTitle(progress))
                    .font(.caption.weight(.semibold))
                Spacer()
                Text(progress.description)
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText(countsDown: isCountdown(progress)))
            }
            ProgressView(value: progress.value)
                .tint(PostureIndicatorStyle.color(for: presentation.indicator))
                .accessibilityLabel(progressTitle(progress))
                .accessibilityValue(progress.description)
        }
    }

    @ViewBuilder
    private var contextualActions: some View {
        if !presentation.quickActions.isEmpty {
            HStack(spacing: 8) {
                ForEach(presentation.quickActions) { action in
                    contextualButton(action)
                }
            }
            .controlSize(.regular)
        }
    }

    @ViewBuilder
    private func contextualButton(_ action: MenuAction) -> some View {
        if action == .pause {
            actionButton(action)
                .buttonStyle(.borderedProminent)
        } else {
            actionButton(action)
                .buttonStyle(.bordered)
        }
    }

    private func actionButton(_ action: MenuAction) -> some View {
        Button {
            perform(action)
        } label: {
            Label(action.title, systemImage: action.systemImage)
                .frame(maxWidth: .infinity)
        }
        .accessibilityLabel(action.accessibilityLabel)
    }

    private var calibrationCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                Image(nsImage: ShrimpMenuBarIconRenderer.image(for: .neutral))
                    .resizable()
                    .frame(width: 40, height: 40)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Personal calibration")
                        .font(.headline)
                    Text(calibrationStepLabel)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.secondary)
                }
            }

            Divider()

            calibrationContent
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(.quaternary)
        )
    }

    @ViewBuilder
    private var calibrationContent: some View {
        switch model.calibrationFlow {
        case .idle:
            EmptyView()

        case .readyUpright:
            calibrationPrompt(
                title: "Sit comfortably upright",
                detail: "Look at your normal working area and keep your head still.",
                button: "Capture upright pose",
                systemImage: "figure.seated.side"
            )

        case .capturingUpright:
            captureProgress(title: "Hold your upright pose…")

        case .readySlouched:
            calibrationPrompt(
                title: "Demonstrate a forward slouch",
                detail: "Move into the forward or downward posture you want unshrimp to catch.",
                button: "Capture forward pose",
                systemImage: "arrow.down.forward"
            )

        case .capturingSlouched:
            captureProgress(title: "Hold your forward pose…")

        case .readySideLean:
            calibrationPrompt(
                title: "Lean one ear toward a shoulder",
                detail: "Keep looking at your screen and tilt sideways. Either side is fine.",
                button: "Capture side-lean pose",
                systemImage: "arrow.left.and.right"
            )

        case .capturingSideLean:
            captureProgress(title: "Hold your side-lean pose…")

        case .success:
            Label("Calibration saved", systemImage: "checkmark.circle.fill")
                .font(.headline)
                .foregroundStyle(.green)
            if let calibration = model.settings.calibration {
                Text(calibrationSummary(calibration))
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
            Button("Done") { model.finishCalibrationFlow() }
                .buttonStyle(.borderedProminent)

        case .failed(let message):
            Label("Calibration needs another try", systemImage: "exclamationmark.triangle.fill")
                .font(.headline)
                .foregroundStyle(.orange)
            Text(message)
                .font(.callout)
                .foregroundStyle(.secondary)
            HStack {
                Button("Try again") { model.captureCalibrationPose() }
                    .buttonStyle(.borderedProminent)
                Button("Cancel") { model.cancelCalibration() }
            }
        }
    }

    private func calibrationPrompt(
        title: String,
        detail: String,
        button: String,
        systemImage: String
    ) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: systemImage)
                .font(.headline)
            Text(detail)
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button(button) { model.captureCalibrationPose() }
                .buttonStyle(.borderedProminent)
            Button("Cancel") { model.cancelCalibration() }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
        }
    }

    private func captureProgress(title: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(title, systemImage: "waveform")
                .font(.headline)
            ProgressView(value: model.calibrationProgress)
                .accessibilityLabel(title)
            Text("Keep still while the samples are checked for stability.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Cancel") { model.cancelCalibration() }
                .buttonStyle(.plain)
        }
    }

    private func perform(_ action: MenuAction) {
        switch action {
        case .pause:
            model.togglePause()
        case .resume:
            model.isPaused ? model.togglePause() : model.startMonitoring()
        case .snooze:
            model.snooze(minutes: 10)
        case .resumeNow:
            model.resumeNow()
        case .startCalibration, .recalibrate:
            model.beginCalibration()
        case .diagnostics:
            windowPresenter.showDiagnostics()
        case .quit:
            model.quit()
        }
    }

    private var calibrationStepLabel: String {
        switch model.calibrationFlow {
        case .readyUpright, .capturingUpright: "Step 1 of 3"
        case .readySlouched, .capturingSlouched: "Step 2 of 3"
        case .readySideLean, .capturingSideLean: "Step 3 of 3"
        case .success: "Complete"
        case .failed: "Try again"
        case .idle: "Not started"
        }
    }

    private func calibrationSummary(_ calibration: PostureCalibration) -> String {
        if let sideSeparation = calibration.sideSeparationDegrees {
            return "Forward range: \(calibration.separationDegrees.formatted(.number.precision(.fractionLength(1))))°. Side range: \(sideSeparation.formatted(.number.precision(.fractionLength(1))))°."
        }
        return "Forward range: \(calibration.separationDegrees.formatted(.number.precision(.fractionLength(1))))°."
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .fill(Color(nsColor: .controlBackgroundColor).opacity(0.82))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(PostureIndicatorStyle.color(for: presentation.indicator).opacity(0.08))
            }
    }

    private var stateAnimation: Animation? {
        MenuMotionPolicy.allowsSpatialTransitions(reduceMotion: reduceMotion)
            ? .snappy(duration: 0.22)
            : nil
    }

    private var progressAnimation: Animation? {
        reduceMotion ? nil : .easeOut(duration: 0.18)
    }

    private var contentTransition: AnyTransition {
        MenuMotionPolicy.allowsSpatialTransitions(reduceMotion: reduceMotion)
            ? .opacity.combined(with: .scale(scale: 0.97))
            : .opacity
    }

    private func progressTitle(_ progress: MenuPresentationProgress) -> String {
        switch progress {
        case .drift: "Posture drift"
        case .countdown: "Reminder countdown"
        }
    }

    private func isCountdown(_ progress: MenuPresentationProgress) -> Bool {
        if case .countdown = progress { return true }
        return false
    }
}
