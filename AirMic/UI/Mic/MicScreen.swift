import SwiftUI

struct MicScreen: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        GeometryReader { geo in
            ScrollView(showsIndicators: false) {
                VStack(spacing: 18) {
                    header
                    SpeakerCard()
                    Spacer(minLength: 4)
                    MicButton(size: min(230, geo.size.width * 0.56))
                    stateText
                    WaveformView(active: model.isLive)
                        .frame(height: 64)
                        .padding(.horizontal, 4)
                    Spacer(minLength: 4)
                    StatusChips()
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
                .padding(.bottom, 16)
                .frame(minHeight: geo.size.height)
            }
        }
        .background(LiveBackground(live: model.isLive))
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                Text("AIR MIC")
                    .font(Theme.display(46))
                    .foregroundStyle(Theme.textPrimary)
                Text("WIRELESS MICROPHONE")
                    .font(Theme.label(14, weight: .heavy))
                    .tracking(3)
                    .foregroundStyle(Theme.orange)
            }
            Spacer()
            if model.isLive, let since = model.liveSince {
                LiveBadge(since: since)
                    .transition(.scale.combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: model.isLive)
    }

    private var stateText: some View {
        let (title, subtitle): (String, String) = {
            switch model.micState {
            case .live: return ("LIVE MICROPHONE", "YOU ARE ON AIR")
            case .starting: return ("STARTING", "OPENING MICROPHONE")
            case .measuring: return ("MEASURING LATENCY", "PLEASE STAY QUIET")
            case .off:
                return model.route.isSafeExternalOutput
                    ? ("MICROPHONE OFF", "TAP TO START")
                    : ("MICROPHONE OFF", "CONNECT A SPEAKER TO START")
            }
        }()
        return ZStack {
            VStack(spacing: 6) {
                Text(title)
                    .font(Theme.display(30))
                    .foregroundStyle(model.isLive ? Theme.orange : Theme.textPrimary)
                Text(subtitle)
                    .font(Theme.label(14, weight: .bold))
                    .tracking(2.6)
                    .foregroundStyle(Theme.textSecondary)
            }
            .multilineTextAlignment(.center)
            .id(title + subtitle)
            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                    removal: .opacity))
        }
        .frame(maxWidth: .infinity, minHeight: 64)
        .clipped()
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: title + subtitle)
    }
}

// MARK: - Live badge

struct LiveBadge: View {
    let since: Date

    var body: some View {
        HStack(spacing: 6) {
            StatusDot(color: .black, pulsing: true)
                .frame(width: 14, height: 14)
            Text("ON AIR")
                .font(Theme.label(13, weight: .black))
                .tracking(1.5)
            TimelineView(.periodic(from: since, by: 1)) { context in
                Text(Formatters.duration(context.date.timeIntervalSince(since)))
                    .font(Theme.label(13, weight: .bold))
                    .monospacedDigit()
            }
        }
        .foregroundStyle(.black)
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Capsule().fill(Theme.orangeGradient))
        .shadow(color: Theme.orange.opacity(0.6), radius: 12)
        .padding(.top, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Live, on air")
    }
}

// MARK: - Background

/// Subtle orange energy rising from the bottom while live.
struct LiveBackground: View {
    let live: Bool
    @EnvironmentObject private var meter: MeterModel

    var body: some View {
        ZStack {
            Theme.background
            RadialGradient(colors: [Theme.orange.opacity(live ? 0.28 + Double(meter.level) * 0.25 : 0.07), .clear],
                           center: .center, startRadius: 10, endRadius: 420)
                .animation(.easeOut(duration: 0.15), value: meter.level)
                .animation(.easeInOut(duration: 0.6), value: live)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Status chips

struct StatusChips: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var meter: MeterModel

    var body: some View {
        HStack(spacing: 8) {
            if model.route.isSafeExternalOutput {
                chip(icon: "timer", text: latencyText, color: Theme.textSecondary)
            }
            chip(icon: model.feedbackGuard ? "shield.lefthalf.filled" : "shield.slash",
                 text: model.feedbackGuard ? "FEEDBACK GUARD" : "GUARD OFF",
                 color: model.feedbackGuard ? Theme.textSecondary : Theme.danger)
            if model.isLive && meter.isClipping {
                chip(icon: "exclamationmark.triangle.fill", text: "PEAK", color: Theme.danger)
                    .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.2), value: meter.isClipping)
    }

    private var latencyText: String {
        if let measured = model.measuredLatencyMs { return "≈ \(Formatters.ms(measured))" }
        let reported = model.route.reportedRoundTripMs
        return reported > 0 ? "≈ \(Formatters.ms(reported)) (iOS)" : "LATENCY —"
    }

    private func chip(icon: String, text: String, color: Color) -> some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold))
            Text(text).font(Theme.label(11, weight: .heavy)).tracking(0.8)
        }
        .foregroundStyle(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Capsule().fill(Theme.surface))
        .overlay(Capsule().strokeBorder(Theme.stroke))
    }
}
