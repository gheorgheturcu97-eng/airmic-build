import SwiftUI

struct SettingsScreen: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 22) {
                    ScreenHeader(title: "SETTINGS", subtitle: "Speaker, engine & safety")

                    group("SPEAKER") {
                        NavigationLink {
                            ConnectionScreen()
                        } label: {
                            speakerRow
                        }
                        .buttonStyle(CardPressStyle())
                    }

                    group("LATENCY") { LatencyPanel() }

                    group("AUDIO ENGINE") {
                        Card {
                            VStack(spacing: 18) {
                                ToggleRow(title: "Feedback Guard", icon: "shield.lefthalf.filled",
                                          detail: "Detects howling and removes it automatically with a narrow notch filter.",
                                          isOn: $model.feedbackGuard)
                                ToggleRow(title: "Low Latency Mode", icon: "hare.fill",
                                          detail: "5 ms processing buffer. Turn off if you hear crackles on older iPhones.",
                                          isOn: $model.lowLatency)
                                ToggleRow(title: "Play With Music Apps", icon: "music.note",
                                          detail: "Keep music from other apps playing under your voice — perfect for karaoke.",
                                          isOn: $model.mixWithOthers)
                            }
                        }
                    }

                    group("APP") {
                        Card {
                            VStack(spacing: 18) {
                                ToggleRow(title: "Keep Screen Awake", icon: "sun.max.fill",
                                          detail: "Prevents auto-lock while you are live.",
                                          isOn: $model.keepScreenAwake)
                                ToggleRow(title: "Haptic Feedback", icon: "hand.tap.fill",
                                          detail: "Vibration on start, stop and warnings.",
                                          isOn: $model.hapticsEnabled)
                            }
                        }
                    }

                    group("SESSION DIAGNOSTICS") { DiagnosticsPanel() }

                    group("PRIVACY") { privacyCard }

                    group("ABOUT") { aboutCard }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .background(Theme.background.ignoresSafeArea())
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(spacing: 12) {
            SectionTitle(title: title)
            content()
        }
    }

    private var speakerRow: some View {
        Card(padding: 16) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Theme.orange.opacity(0.15))
                    BluetoothGlyph()
                        .stroke(Theme.orange, style: StrokeStyle(lineWidth: 2.6, lineCap: .round, lineJoin: .round))
                        .frame(width: 16, height: 26)
                }
                .frame(width: 46, height: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Speaker Connection")
                        .font(Theme.label(18, weight: .heavy))
                        .foregroundStyle(Theme.textPrimary)
                    Text(model.route.isSafeExternalOutput
                         ? "\(model.route.outputName) · \(model.route.connectionType)"
                         : "Not connected")
                        .font(Theme.body(13))
                        .foregroundStyle(model.route.isSafeExternalOutput ? Theme.textSecondary : Theme.danger)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private var privacyCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "lock.shield.fill").foregroundStyle(Theme.orange)
                    Text("NO RECORDING. EVER.")
                        .font(Theme.label(16, weight: .heavy))
                        .tracking(1)
                }
                Text("Your voice is processed in real time and sent straight to the speaker. Air Mic does not record, store or upload any audio, and has no network or analytics code.")
                    .font(Theme.body(14))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                HStack {
                    Text("MICROPHONE ACCESS")
                        .font(Theme.label(12, weight: .heavy))
                        .tracking(1.2)
                        .foregroundStyle(Theme.textTertiary)
                    Spacer()
                    Text(permissionText)
                        .font(Theme.label(15, weight: .bold))
                        .foregroundStyle(model.permission == .denied ? Theme.danger : Theme.textPrimary)
                }
                Button("MANAGE IN iOS SETTINGS") { model.openAppSettings() }
                    .buttonStyle(PillButtonStyle(filled: false))
            }
        }
    }

    private var permissionText: String {
        switch model.permission {
        case .granted: return "Allowed"
        case .denied: return "Denied"
        case .undetermined: return "Not asked yet"
        }
    }

    private var aboutCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("AIR MIC")
                        .font(Theme.display(24))
                    Spacer()
                    Text("Version \(appVersion)")
                        .font(Theme.label(13, weight: .bold))
                        .foregroundStyle(Theme.textTertiary)
                }
                Text("Air Mic is an independent app that works with any Bluetooth speaker, including JBL speakers. It is not made, endorsed or supported by HARMAN International or JBL. JBL is a trademark of HARMAN International Industries, Inc.")
                    .font(Theme.body(13))
                    .foregroundStyle(Theme.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var appVersion: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }
}

struct ToggleRow: View {
    let title: String
    let icon: String
    let detail: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Theme.orange)
                    .frame(width: 24)
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(Theme.label(17, weight: .heavy))
                        .foregroundStyle(Theme.textPrimary)
                    Text(detail)
                        .font(Theme.body(13))
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .tint(Theme.orange)
    }
}

/// Shows iOS-reported latency and runs the real acoustic loopback measurement.
struct LatencyPanel: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top) {
                    metric(title: "MEASURED", value: model.measuredLatencyMs.map(Formatters.ms) ?? "—",
                           highlight: true)
                    Spacer()
                    metric(title: "iOS REPORTED",
                           value: model.route.reportedRoundTripMs > 0 ? Formatters.ms(model.route.reportedRoundTripMs) : "—",
                           highlight: false)
                }

                if let ms = model.measuredLatencyMs {
                    Text(verdict(ms))
                        .font(Theme.body(14, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Text("The test plays 4 short beeps through the speaker and times how long they take to reach the iPhone microphone. Use a quiet room, speaker volume at least 50%, 0.5–1 m away.")
                    .font(Theme.body(13))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                if let message = model.latencyMessage {
                    Text(message)
                        .font(Theme.body(13, weight: .semibold))
                        .foregroundStyle(Theme.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button {
                    model.measureLatency()
                } label: {
                    if model.isMeasuringLatency {
                        HStack(spacing: 10) {
                            ProgressView().tint(.black)
                            Text("LISTENING…")
                        }
                    } else {
                        Label("MEASURE LATENCY", systemImage: "waveform.path.ecg")
                    }
                }
                .buttonStyle(PillButtonStyle(filled: true))
                .allowsHitTesting(!model.isMeasuringLatency)
            }
        }
    }

    private func metric(title: String, value: String, highlight: Bool) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(Theme.label(11, weight: .heavy))
                .tracking(1.3)
                .foregroundStyle(Theme.textTertiary)
            Text(value)
                .font(Theme.display(34))
                .monospacedDigit()
                .foregroundStyle(highlight ? Theme.orange : Theme.textPrimary)
        }
    }

    private func verdict(_ ms: Double) -> String {
        switch ms {
        case ..<120: return "Excellent — feels almost instant."
        case ..<200: return "Good for speech. A slight delay is audible to you, not to the audience."
        case ..<300: return "Typical Bluetooth delay. Fine for announcements; singing may feel late."
        default: return "High delay. Try another speaker or move closer to the iPhone."
        }
    }
}

/// Counters that help verify long-run stability (e.g. the 15-minute test).
struct DiagnosticsPanel: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Card {
            VStack(spacing: 0) {
                if let since = model.liveSince {
                    TimelineView(.periodic(from: since, by: 1)) { context in
                        InfoRow(title: "LIVE FOR", value: Formatters.duration(context.date.timeIntervalSince(since)),
                                valueColor: Theme.orange)
                    }
                } else {
                    InfoRow(title: "LIVE FOR", value: "Off")
                }
                InfoRow(title: "LONGEST SESSION", value: Formatters.duration(model.diagnostics.longestSession))
                InfoRow(title: "SESSIONS STARTED", value: "\(model.diagnostics.sessionsStarted)")
                InfoRow(title: "ENGINE RESTARTS", value: "\(model.diagnostics.engineRestarts)")
                InfoRow(title: "INTERRUPTIONS", value: "\(model.diagnostics.interruptions)")
                InfoRow(title: "ROUTE CHANGES", value: "\(model.diagnostics.routeChanges)")
                InfoRow(title: "FEEDBACK EVENTS", value: "\(model.diagnostics.feedbackEvents)", isLast: true)
            }
        }
    }
}
