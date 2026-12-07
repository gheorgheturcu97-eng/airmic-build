import SwiftUI

/// The hero control: a large orange disc that breathes when idle and pulses
/// with the voice when live.
struct MicButton: View {
    let size: CGFloat
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var meter: MeterModel
    @State private var breathe = false

    private var live: Bool { model.micState == .live }
    private var connected: Bool { model.route.isSafeExternalOutput }

    var body: some View {
        let level = CGFloat(live ? meter.level : 0)

        Button {
            model.toggleMic()
        } label: {
            ZStack {
                // Ambient glow.
                Circle()
                    .fill(RadialGradient(colors: [Theme.orange.opacity(live ? 0.55 : (connected ? 0.22 : 0.06)), .clear],
                                         center: .center, startRadius: size * 0.35, endRadius: size * 0.95))
                    .frame(width: size * 1.9, height: size * 1.9)
                    .scaleEffect(1 + level * 0.3)

                // Expanding broadcast rings.
                if live {
                    ForEach(0..<3, id: \.self) { i in
                        BroadcastRing(delay: Double(i) * 0.7)
                            .frame(width: size, height: size)
                    }
                }

                // Voice-reactive halo.
                Circle()
                    .strokeBorder(Theme.orange.opacity(0.75), lineWidth: 3)
                    .frame(width: size * 1.14, height: size * 1.14)
                    .scaleEffect(1 + level * 0.28)
                    .opacity(live ? 0.4 + Double(level) * 0.6 : 0)

                // The disc.
                Circle()
                    .fill(connected || live
                          ? AnyShapeStyle(Theme.orangeGradient)
                          : AnyShapeStyle(LinearGradient(colors: [Theme.surfaceRaised, Theme.surface],
                                                         startPoint: .top, endPoint: .bottom)))
                    .overlay(
                        Circle().strokeBorder(connected || live ? Color.white.opacity(0.28) : Theme.orange.opacity(0.7),
                                              lineWidth: connected || live ? 1 : 3)
                    )
                    .overlay(
                        // Top highlight for a moulded, premium look.
                        Circle()
                            .trim(from: 0.55, to: 0.95)
                            .stroke(Color.white.opacity(connected || live ? 0.35 : 0.08),
                                    style: StrokeStyle(lineWidth: 2, lineCap: .round))
                            .padding(8)
                    )
                    .frame(width: size, height: size)
                    .shadow(color: Theme.orange.opacity(live ? 0.75 : (connected ? 0.35 : 0)),
                            radius: live ? 26 + level * 34 : 18)
                    .scaleEffect(live ? 1 + level * 0.09 : (breathe ? 1.0 : 0.965))

                // Icon.
                Group {
                    if model.micState == .starting {
                        ProgressView().controlSize(.large).tint(.black)
                    } else if model.micState == .measuring {
                        Image(systemName: "waveform.badge.magnifyingglass")
                    } else {
                        Image(systemName: connected || live ? "mic.fill" : "mic.slash.fill")
                    }
                }
                .font(.system(size: size * 0.33, weight: .bold))
                .foregroundStyle(connected || live ? Color.black : Theme.orange)
                .scaleEffect(live ? 1 + level * 0.06 : 1)
            }
            .frame(width: size * 1.3, height: size * 1.3)
            .contentShape(Circle())
        }
        .buttonStyle(MicPressStyle())
        .animation(.easeOut(duration: 0.09), value: level)
        .animation(.spring(response: 0.5, dampingFraction: 0.7), value: live)
        .animation(.easeInOut(duration: 0.3), value: connected)
        .onAppear {
            withAnimation(.easeInOut(duration: 1.8).repeatForever(autoreverses: true)) { breathe = true }
        }
        .accessibilityLabel(live ? "Stop microphone" : "Start microphone")
        .accessibilityHint(connected ? "" : "Connect a speaker first")
    }
}

private struct MicPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .animation(.spring(response: 0.22, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

private struct BroadcastRing: View {
    let delay: Double
    @State private var expand = false

    var body: some View {
        Circle()
            .strokeBorder(Theme.orange, lineWidth: 2)
            .scaleEffect(expand ? 1.75 : 1)
            .opacity(expand ? 0 : 0.7)
            .onAppear {
                withAnimation(.easeOut(duration: 2.1).repeatForever(autoreverses: false).delay(delay)) {
                    expand = true
                }
            }
    }
}
