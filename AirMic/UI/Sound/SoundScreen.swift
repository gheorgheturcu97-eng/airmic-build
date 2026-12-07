import SwiftUI

struct SoundScreen: View {
    @EnvironmentObject private var model: AppModel

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 22) {
                HStack(alignment: .bottom) {
                    ScreenHeader(title: "SOUND", subtitle: "Voice presets & tone")
                    if model.isLive { InputMeter().frame(width: 84) }
                }

                VStack(spacing: 12) {
                    SectionTitle(title: "VOICE PRESETS",
                                 trailing: model.settings.isModified ? "EDITED" : nil)
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(VoicePreset.allCases) { preset in
                            PresetCard(preset: preset,
                                       selected: model.settings.basePreset == preset,
                                       edited: model.settings.basePreset == preset && model.settings.isModified) {
                                withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                    model.selectPreset(preset)
                                }
                            }
                        }
                    }
                }

                VStack(spacing: 12) {
                    SectionTitle(title: "SOUND CONTROL", trailing: model.isLive ? "LIVE" : nil)

                    Card {
                        VStack(spacing: 22) {
                            ControlSlider(title: "MIC GAIN", icon: "mic.fill",
                                          value: model.settings.micGainDB,
                                          range: AudioSettings.micGainRange, step: 0.5,
                                          haptics: model.hapticsEnabled,
                                          format: Formatters.dB) { model.set(\.micGainDB, $0) }
                            ControlSlider(title: "MASTER OUTPUT", icon: "speaker.wave.3.fill",
                                          value: model.settings.masterLevel,
                                          range: 0...1, step: 0.01,
                                          haptics: model.hapticsEnabled,
                                          format: Formatters.percent) { model.set(\.masterLevel, $0) }
                        }
                    }

                    Card {
                        VStack(spacing: 22) {
                            ControlSlider(title: "BASS", icon: "dial.low.fill",
                                          value: model.settings.bassDB,
                                          range: AudioSettings.toneRange, bipolar: true, step: 0.5,
                                          haptics: model.hapticsEnabled,
                                          format: Formatters.dB) { model.set(\.bassDB, $0) }
                            ControlSlider(title: "MID", icon: "dial.medium.fill",
                                          value: model.settings.midDB,
                                          range: AudioSettings.toneRange, bipolar: true, step: 0.5,
                                          haptics: model.hapticsEnabled,
                                          format: Formatters.dB) { model.set(\.midDB, $0) }
                            ControlSlider(title: "TREBLE", icon: "dial.high.fill",
                                          value: model.settings.trebleDB,
                                          range: AudioSettings.toneRange, bipolar: true, step: 0.5,
                                          haptics: model.hapticsEnabled,
                                          format: Formatters.dB) { model.set(\.trebleDB, $0) }
                        }
                    }

                    Card {
                        VStack(spacing: 22) {
                            ControlSlider(title: "VOICE CLARITY", icon: "waveform",
                                          value: model.settings.clarity,
                                          range: 0...1, step: 0.01,
                                          haptics: model.hapticsEnabled,
                                          format: Formatters.percent) { model.set(\.clarity, $0) }
                            if model.settings.basePreset == .karaoke {
                                ControlSlider(title: "REVERB", icon: "sparkles",
                                              value: model.settings.reverb,
                                              range: 0...0.5, step: 0.01,
                                              haptics: model.hapticsEnabled,
                                              format: Formatters.percent) { model.set(\.reverb, $0) }
                                    .transition(.opacity.combined(with: .move(edge: .top)))
                            }
                        }
                    }
                    .animation(.easeInOut(duration: 0.25), value: model.settings.basePreset)
                }

                Button {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { model.resetAudio() }
                } label: {
                    Label("RESET AUDIO", systemImage: "arrow.counterclockwise")
                }
                .buttonStyle(PillButtonStyle(filled: false))

                Text("Changes apply instantly, also while you are live. A built-in limiter always protects the speaker from clipping.")
                    .font(Theme.body(13))
                    .foregroundStyle(Theme.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 8)
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .background(Theme.background.ignoresSafeArea())
    }
}

struct PresetCard: View {
    let preset: VoicePreset
    let selected: Bool
    let edited: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    ZStack {
                        Circle().fill(selected ? Color.black.opacity(0.18) : Theme.orange.opacity(0.14))
                        Image(systemName: preset.symbol)
                            .font(.system(size: 18, weight: .bold))
                            .foregroundStyle(selected ? Color.black : Theme.orange)
                    }
                    .frame(width: 42, height: 42)
                    Spacer()
                    if selected {
                        Text(edited ? "EDITED" : "ACTIVE")
                            .font(Theme.label(11, weight: .black))
                            .tracking(1)
                            .foregroundStyle(Theme.orange)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Capsule().fill(Color.black))
                    }
                }
                Spacer(minLength: 0)
                Text(preset.title)
                    .font(Theme.label(19, weight: .black))
                    .tracking(0.8)
                    .foregroundStyle(selected ? Color.black : Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text(preset.subtitle)
                    .font(Theme.body(13, weight: .medium))
                    .foregroundStyle(selected ? Color.black.opacity(0.72) : Theme.textSecondary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .fill(selected
                          ? AnyShapeStyle(Theme.orangeGradient)
                          : AnyShapeStyle(LinearGradient(colors: [Theme.surfaceRaised, Theme.surface],
                                                         startPoint: .top, endPoint: .bottom)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(selected ? Color.clear : Theme.stroke, lineWidth: 1)
            )
            .shadow(color: selected ? Theme.orange.opacity(0.45) : .clear, radius: 16, y: 6)
        }
        .buttonStyle(CardPressStyle())
        .accessibilityLabel("\(preset.title) preset. \(preset.subtitle)")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Compact live input meter shown while the mic is on.
struct InputMeter: View {
    @EnvironmentObject private var meter: MeterModel

    var body: some View {
        VStack(alignment: .trailing, spacing: 4) {
            Text("INPUT")
                .font(Theme.label(10, weight: .heavy))
                .tracking(1.4)
                .foregroundStyle(Theme.textTertiary)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.white.opacity(0.08))
                    Capsule()
                        .fill(meter.isClipping ? AnyShapeStyle(Theme.danger) : AnyShapeStyle(Theme.orangeGradient))
                        .frame(width: geo.size.width * CGFloat(meter.level))
                        .animation(.easeOut(duration: 0.08), value: meter.level)
                }
            }
            .frame(height: 8)
        }
        .padding(.bottom, 6)
        .accessibilityHidden(true)
    }
}
