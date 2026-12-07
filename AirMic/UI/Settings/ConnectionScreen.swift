import SwiftUI

/// Dedicated speaker-connection page. Everything shown here comes from
/// AVAudioSession's current route — the public, documented source.
struct ConnectionScreen: View {
    var showsDoneButton = false
    @EnvironmentObject private var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var glow = false

    private var route: RouteInfo { model.route }
    private var connected: Bool { route.isSafeExternalOutput }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {
                hero

                Card {
                    VStack(spacing: 0) {
                        InfoRow(title: "ACTIVE OUTPUT", value: route.outputName)
                        InfoRow(title: "CONNECTION TYPE", value: route.connectionType)
                        InfoRow(title: "BLUETOOTH AUDIO",
                                value: route.isBluetooth ? "Connected" : "Not connected",
                                valueColor: route.isBluetooth ? Theme.success : Theme.danger)
                        InfoRow(title: "MICROPHONE", value: route.inputName)
                        InfoRow(title: "SAMPLE RATE",
                                value: route.sampleRate > 0 ? String(format: "%.1f kHz", route.sampleRate / 1000) : "—")
                        InfoRow(title: "OUTPUT DELAY (iOS)",
                                value: route.outputLatency > 0 ? Formatters.ms(route.outputLatency * 1000) : "—",
                                isLast: true)
                    }
                }

                RoutePickerButton {
                    Label("OPEN AUDIO OUTPUT PICKER", systemImage: "airplayaudio")
                        .font(Theme.label(15, weight: .heavy))
                        .tracking(1.2)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(Capsule().fill(Theme.orangeGradient))
                }

                if !connected { instructions }

                if route.hasHighLatencyWarning {
                    NoteCard(icon: "exclamationmark.triangle.fill", title: "AIRPLAY IS NOT LIVE AUDIO",
                             text: "AirPlay buffers about 2 seconds. Your voice will arrive very late. Use a Bluetooth connection for live microphone use.")
                }

                NoteCard(icon: "info.circle.fill", title: "HOW AIR MIC CONNECTS",
                         text: "Air Mic plays your voice through the standard Bluetooth audio profile (A2DP), chosen with the iOS audio picker. Speaker-specific features — EQ, light shows, PartyBoost / Auracast linking, battery level, firmware — use a separate Bluetooth Low Energy control channel that only the manufacturer's app can access. Air Mic does not use or imitate it.")

                NoteCard(icon: "timer", title: "ABOUT BLUETOOTH DELAY",
                         text: "Bluetooth audio is buffered inside the speaker, usually 150–300 ms in total. No app can remove this delay. The audience hears you clearly; you may notice a slight echo yourself. Measure the real value in SETTINGS → LATENCY.")
            }
            .padding(.horizontal, 20)
            .padding(.vertical, 16)
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Speaker Connection")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbarBackground(Theme.background, for: .navigationBar)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .toolbar {
            if showsDoneButton {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                        .font(Theme.label(17, weight: .heavy))
                        .foregroundStyle(Theme.orange)
                }
            }
        }
        .onAppear {
            model.refreshRoute()
            withAnimation(.easeInOut(duration: 1.6).repeatForever(autoreverses: true)) { glow = true }
        }
    }

    private var hero: some View {
        VStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [(connected ? Theme.orange : Theme.danger).opacity(glow ? 0.45 : 0.2), .clear],
                                         center: .center, startRadius: 10, endRadius: 110))
                    .frame(width: 220, height: 220)
                Circle()
                    .fill(Theme.surfaceRaised)
                    .overlay(Circle().strokeBorder(connected ? Theme.orange : Theme.danger.opacity(0.6), lineWidth: 2))
                    .frame(width: 130, height: 130)
                Image(systemName: "hifispeaker.fill")
                    .font(.system(size: 56, weight: .bold))
                    .foregroundStyle(connected ? Theme.orange : Theme.textTertiary)
                ZStack {
                    Circle().fill(connected ? Theme.orange : Theme.surfaceRaised)
                    BluetoothGlyph()
                        .stroke(connected ? Color.black : Theme.textTertiary,
                                style: StrokeStyle(lineWidth: 2.2, lineCap: .round, lineJoin: .round))
                        .frame(width: 12, height: 20)
                }
                .frame(width: 38, height: 38)
                .overlay(Circle().strokeBorder(Theme.background, lineWidth: 3))
                .offset(x: 46, y: 46)
            }
            .frame(height: 200)

            Text(connected ? route.outputName : "NO SPEAKER")
                .font(Theme.display(32))
                .foregroundStyle(Theme.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
            HStack(spacing: 6) {
                StatusDot(color: connected ? Theme.success : Theme.danger, pulsing: !connected)
                Text(connected ? "READY FOR LIVE AUDIO" : "CONNECT A BLUETOOTH SPEAKER")
                    .font(Theme.label(13, weight: .heavy))
                    .tracking(1.4)
                    .foregroundStyle(connected ? Theme.textSecondary : Theme.danger)
            }
        }
    }

    private var instructions: some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                Text("CONNECT YOUR JBL SPEAKER")
                    .font(Theme.label(17, weight: .heavy))
                    .tracking(1.2)
                    .foregroundStyle(Theme.textPrimary)
                StepRow(number: 1, text: "Turn on the speaker and press its Bluetooth button until the light flashes (pairing mode).")
                StepRow(number: 2, text: "On the iPhone open Settings → Bluetooth and tap the speaker's name. Wait for “Connected”.")
                StepRow(number: 3, text: "Come back to Air Mic and tap OPEN AUDIO OUTPUT PICKER. Make sure the speaker is selected.")
                StepRow(number: 4, text: "Already paired? Just switch the speaker on — iOS reconnects automatically, then select it in the picker.")
            }
        }
    }
}

struct InfoRow: View {
    let title: String
    let value: String
    var valueColor: Color = Theme.textPrimary
    var isLast = false

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(title)
                    .font(Theme.label(12, weight: .heavy))
                    .tracking(1.2)
                    .foregroundStyle(Theme.textTertiary)
                Spacer(minLength: 12)
                Text(value)
                    .font(Theme.label(16, weight: .bold))
                    .foregroundStyle(valueColor)
                    .multilineTextAlignment(.trailing)
                    .lineLimit(2)
            }
            .padding(.vertical, 12)
            if !isLast {
                Rectangle().fill(Theme.stroke).frame(height: 1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

struct StepRow: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(Theme.label(15, weight: .black))
                .foregroundStyle(.black)
                .frame(width: 28, height: 28)
                .background(Circle().fill(Theme.orange))
            Text(text)
                .font(Theme.body(15))
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct NoteCard: View {
    let icon: String
    let title: String
    let text: String

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Label {
                    Text(title)
                        .font(Theme.label(14, weight: .heavy))
                        .tracking(1.2)
                        .foregroundStyle(Theme.textPrimary)
                } icon: {
                    Image(systemName: icon).foregroundStyle(Theme.orange)
                }
                Text(text)
                    .font(Theme.body(14))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
