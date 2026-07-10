import SwiftUI

struct DiagnosticsView: View {
    @ObservedObject var model: PostureAppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "waveform.path.ecg")
                    .font(.title2)
                    .foregroundStyle(.tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Motion diagnostics")
                        .font(.title3.weight(.semibold))
                    Text("Live values from the shared headphone stream")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    model.refreshStatus()
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
            }

            GroupBox {
                Grid(alignment: .leading, horizontalSpacing: 16, verticalSpacing: 9) {
                    diagnosticRow("Motion", systemImage: "sensor", value: model.authorization.displayName)
                    diagnosticRow("Connection", systemImage: "airpodspro", value: model.connectionState.displayName)
                    diagnosticRow(
                        "Sample rate",
                        systemImage: "speedometer",
                        value: "\(model.samplesPerSecond.formatted(.number.precision(.fractionLength(1)))) samples/s"
                    )
                    Divider().gridCellColumns(3)
                    diagnosticRow("Pitch", systemImage: "arrow.up.and.down", value: angle(model.pitchDegrees))
                    diagnosticRow("Roll", systemImage: "arrow.left.and.right", value: angle(model.rollDegrees))
                    diagnosticRow("Yaw", systemImage: "arrow.clockwise", value: angle(model.yawDegrees))
                }
                .font(.callout.monospacedDigit())
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(20)
        .frame(width: 360)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func diagnosticRow(_ title: String, systemImage: String, value: String) -> some View {
        GridRow {
            Image(systemName: systemImage)
                .frame(width: 16)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text(title)
                .foregroundStyle(.secondary)
            Text(value)
                .textSelection(.enabled)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title), \(value)")
    }

    private func angle(_ value: Double) -> String {
        "\(value.formatted(.number.precision(.fractionLength(1))))°"
    }
}
