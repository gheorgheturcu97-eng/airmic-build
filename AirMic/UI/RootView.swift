import SwiftUI

enum AppTab: String, CaseIterable, Identifiable {
    case mic, sound, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .mic: return "MIC"
        case .sound: return "SOUND"
        case .settings: return "SETTINGS"
        }
    }

    var icon: String {
        switch self {
        case .mic: return "mic.fill"
        case .sound: return "slider.vertical.3"
        case .settings: return "gearshape.fill"
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var meter: MeterModel
    @State private var tab: AppTab = AppTab(rawValue: UserDefaults.standard.string(forKey: "AirMicTab") ?? "") ?? .mic

    var body: some View {
        ZStack {
            Theme.background.ignoresSafeArea()
            Group {
                switch tab {
                case .mic: MicScreen()
                case .sound: SoundScreen()
                case .settings: SettingsScreen()
                }
            }
            .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.2), value: tab)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            BottomBar(tab: $tab)
        }
        .overlay(alignment: .top) {
            BannerHost()
        }
        .sheet(isPresented: $model.showConnection) {
            NavigationStack {
                ConnectionScreen(showsDoneButton: true)
            }
            .environmentObject(model)
            .environmentObject(meter)
            .presentationDragIndicator(.visible)
            .presentationBackground(Theme.background)
        }
        .alert("Microphone Access Needed", isPresented: $model.showPermissionAlert) {
            Button("Open Settings") { model.openAppSettings() }
            Button("Not Now", role: .cancel) {}
        } message: {
            Text("Air Mic needs the microphone to send your voice to the speaker. Nothing is recorded or stored.")
        }
    }
}

// MARK: - Bottom navigation

struct BottomBar: View {
    @Binding var tab: AppTab
    @EnvironmentObject private var model: AppModel
    @Namespace private var indicator

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases) { item in
                Button {
                    guard tab != item else { return }
                    Haptics.selection(model.hapticsEnabled)
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) { tab = item }
                } label: {
                    VStack(spacing: 6) {
                        ZStack {
                            if tab == item {
                                Capsule()
                                    .fill(Theme.orange)
                                    .frame(width: 30, height: 3)
                                    .matchedGeometryEffect(id: "indicator", in: indicator)
                            }
                        }
                        .frame(height: 3)

                        ZStack(alignment: .topTrailing) {
                            Image(systemName: item.icon)
                                .font(.system(size: 21, weight: .bold))
                                .frame(height: 24)
                            if item == .mic && model.isLive && tab != .mic {
                                Circle()
                                    .fill(Theme.orange)
                                    .frame(width: 9, height: 9)
                                    .overlay(Circle().strokeBorder(Color.black, lineWidth: 2))
                                    .offset(x: 7, y: -3)
                            }
                        }
                        Text(item.title)
                            .font(Theme.label(12, weight: .heavy))
                            .tracking(1.5)
                    }
                    .foregroundStyle(tab == item ? Theme.orange : Theme.textTertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.bottom, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.title.capitalized)
                .accessibilityAddTraits(tab == item ? .isSelected : [])
            }
        }
        .background(
            Color(white: 0.035)
                .overlay(alignment: .top) { Rectangle().fill(Theme.stroke).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        )
    }
}

// MARK: - Banners

struct BannerHost: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        ZStack {
            if let banner = model.banner {
                BannerView(banner: banner,
                           onAction: { model.perform($0) },
                           onClose: { model.banner = nil })
                    .id(banner.id)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: banner.id) {
                        guard [.info, .success, .feedback].contains(banner.kind) else { return }
                        try? await Task.sleep(nanoseconds: 4_500_000_000)
                        if model.banner?.id == banner.id { model.banner = nil }
                    }
            }
        }
        .padding(.horizontal, 14)
        .animation(.spring(response: 0.4, dampingFraction: 0.8), value: model.banner?.id)
    }
}

struct BannerView: View {
    let banner: AppModel.Banner
    let onAction: (AppModel.Banner.Action) -> Void
    let onClose: () -> Void

    private var accent: Color {
        switch banner.kind {
        case .info, .feedback: return Theme.orange
        case .success: return Theme.success
        case .warning: return Theme.orangeHot
        case .error: return Theme.danger
        }
    }

    private var icon: String {
        switch banner.kind {
        case .info: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        case .feedback: return "waveform.badge.minus"
        }
    }

    private var actionTitle: String? {
        switch banner.action {
        case .resume: return "RESUME"
        case .connectSpeaker: return "CONNECT"
        case .openSettings: return "SETTINGS"
        case nil: return nil
        }
    }

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 22, weight: .bold))
                .foregroundStyle(accent)
            VStack(alignment: .leading, spacing: 2) {
                Text(banner.title)
                    .font(Theme.label(15, weight: .heavy))
                    .tracking(1)
                    .foregroundStyle(Theme.textPrimary)
                Text(banner.message)
                    .font(Theme.body(13))
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 4)
            if let action = banner.action, let title = actionTitle {
                Button(title) { onAction(action) }
                    .font(Theme.label(13, weight: .black))
                    .tracking(1)
                    .foregroundStyle(.black)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(accent))
            }
            Button(action: onClose) {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .heavy))
                    .foregroundStyle(Theme.textTertiary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Dismiss")
        }
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color(white: 0.11))
                .shadow(color: .black.opacity(0.6), radius: 20, y: 8)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(accent.opacity(0.6), lineWidth: 1.5)
        )
        .accessibilityElement(children: .contain)
    }
}
