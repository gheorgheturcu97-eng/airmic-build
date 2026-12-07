import SwiftUI

struct SpeakerCard: View {
    @EnvironmentObject private var model: AppModel

    private var connected: Bool { model.route.isSafeExternalOutput }

    var body: some View {
        Card(padding: 16) {
            VStack(spacing: 14) {
                Button {
                    model.showConnection = true
                } label: {
                    HStack(spacing: 14) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(connected ? Theme.orange.opacity(0.16) : Color.white.opacity(0.06))
                            BluetoothGlyph()
                                .stroke(connected ? Theme.orange : Theme.textTertiary,
                                        style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                                .frame(width: 20, height: 30)
                        }
                        .frame(width: 54, height: 54)

                        VStack(alignment: .leading, spacing: 5) {
                            Text(connected ? model.route.outputName : "No speaker connected")
                                .font(Theme.label(20, weight: .heavy))
                                .foregroundStyle(Theme.textPrimary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            HStack(spacing: 4) {
                                StatusDot(color: connected ? Theme.success : Theme.danger, pulsing: !connected)
                                Text(connected ? "CONNECTED · \(model.route.connectionType.uppercased())"
                                               : "NOT CONNECTED")
                                    .font(Theme.label(12, weight: .bold))
                                    .tracking(1)
                                    .foregroundStyle(connected ? Theme.textSecondary : Theme.danger)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                        }
                        Spacer(minLength: 4)
                        Image(systemName: "chevron.right")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("Shows speaker connection details")

                RoutePickerButton {
                    HStack(spacing: 8) {
                        Image(systemName: "hifispeaker.2.fill")
                        Text("CHANGE SPEAKER")
                    }
                    .font(Theme.label(15, weight: .heavy))
                    .tracking(1.4)
                    .foregroundStyle(connected ? Theme.orange : .black)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(
                        Capsule().fill(connected ? AnyShapeStyle(Color.clear) : AnyShapeStyle(Theme.orangeGradient))
                    )
                    .overlay(Capsule().strokeBorder(Theme.orange, lineWidth: connected ? 2 : 0))
                }
            }
        }
        .overlay(
            RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                .strokeBorder(connected ? Color.clear : Theme.danger.opacity(0.45), lineWidth: 1.5)
        )
        .animation(.easeInOut(duration: 0.3), value: connected)
    }
}
