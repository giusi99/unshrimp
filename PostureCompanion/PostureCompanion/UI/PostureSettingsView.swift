import SwiftUI

struct PostureSettingsView: View {
    @ObservedObject var model: PostureAppModel
    @State private var showsAdvanced = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Tuning")
                        .font(.title2.weight(.semibold))
                    Text("Choose how quickly unshrimp reacts to forward and side tilt.")
                        .foregroundStyle(.secondary)
                }

                GroupBox("Posture response") {
                    VStack(alignment: .leading, spacing: 10) {
                        Picker("Sensitivity", selection: sensitivityBinding) {
                            ForEach(SensitivityPreset.allCases) { preset in
                                Text(preset.rawValue).tag(preset)
                            }
                        }
                        .pickerStyle(.segmented)

                        Text(sensitivityDescription)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 4)
                }

                GroupBox("Reminders") {
                    VStack(alignment: .leading, spacing: 12) {
                        settingSlider(
                            title: "Alert delay",
                            value: model.settings.postureConfiguration.alertDelay,
                            range: 3...60,
                            step: 1,
                            formattedValue: "\(Int(model.settings.postureConfiguration.alertDelay)) sec"
                        ) { model.setAlertDelay($0) }

                        settingSlider(
                            title: "Reminder cooldown",
                            value: model.settings.reminderCooldown / 60,
                            range: 1...30,
                            step: 1,
                            formattedValue: "\(Int(model.settings.reminderCooldown / 60)) min"
                        ) { model.setCooldown($0 * 60) }

                        Toggle(
                            "Play alert sound",
                            isOn: Binding(
                                get: { model.settings.playAlertSound },
                                set: { model.setAlertSoundEnabled($0) }
                            )
                        )
                        .accessibilityHint("Plays the bundled sound once when posture turns red.")
                    }
                    .padding(.top, 4)
                }

                DisclosureGroup("Advanced", isExpanded: $showsAdvanced) {
                    VStack(alignment: .leading, spacing: 14) {
                        settingSlider(
                            title: "Recovery duration",
                            value: model.settings.postureConfiguration.recoveryDuration,
                            range: 0.5...5,
                            step: 0.5,
                            formattedValue: "\(model.settings.postureConfiguration.recoveryDuration.formatted(.number.precision(.fractionLength(1)))) sec"
                        ) { model.setRecoveryDuration($0) }

                        Divider()

                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Restore tuning defaults")
                                Text("Calibration and permission choices are kept.")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Reset") { model.resetTuning() }
                        }
                    }
                    .padding(.top, 10)
                }
            }
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(width: 440, height: 520)
    }

    private var sensitivityBinding: Binding<SensitivityPreset> {
        Binding(
            get: { model.sensitivityPreset },
            set: { model.setSensitivityPreset($0) }
        )
    }

    private var sensitivityDescription: String {
        switch model.sensitivityPreset {
        case .responsive: "Responds to smaller posture changes."
        case .balanced: "A comfortable balance for everyday work."
        case .relaxed: "Allows more movement before warning."
        }
    }

    private func settingSlider(
        title: String,
        value: Double,
        range: ClosedRange<Double>,
        step: Double,
        formattedValue: String,
        onChange: @escaping (Double) -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title)
                Spacer()
                Text(formattedValue)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(
                value: Binding(get: { value }, set: onChange),
                in: range,
                step: step
            )
            .accessibilityLabel(title)
            .accessibilityValue(formattedValue)
        }
    }
}
