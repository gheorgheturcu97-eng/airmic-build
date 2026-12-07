import SwiftUI

/// Visual language: deep black, charcoal surfaces, one strong orange accent,
/// bold condensed type. Inspired by speaker-companion apps; no Liquid Glass.
enum Theme {
    static let orange = Color(red: 1.0, green: 0.40, blue: 0.0)          // #FF6600
    static let orangeHot = Color(red: 1.0, green: 0.55, blue: 0.12)      // highlight
    static let orangeDeep = Color(red: 0.80, green: 0.25, blue: 0.0)     // shadow side
    static let background = Color(red: 0.0, green: 0.0, blue: 0.0)
    static let surface = Color(red: 0.086, green: 0.086, blue: 0.090)    // #161617
    static let surfaceRaised = Color(red: 0.125, green: 0.125, blue: 0.13)
    static let stroke = Color.white.opacity(0.08)
    static let textPrimary = Color.white
    static let textSecondary = Color(white: 0.60)
    static let textTertiary = Color(white: 0.38)
    static let danger = Color(red: 1.0, green: 0.27, blue: 0.23)
    static let success = Color(red: 0.25, green: 0.85, blue: 0.45)

    static let cardRadius: CGFloat = 22

    static var orangeGradient: LinearGradient {
        LinearGradient(colors: [orangeHot, orange, orangeDeep],
                       startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    /// Display type: heavy + condensed, sporty.
    static func display(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black).width(.condensed)
    }

    static func label(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .system(size: size, weight: weight).width(.condensed)
    }

    static func body(_ size: CGFloat = 15, weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight)
    }
}

// MARK: - Shared building blocks

struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .fill(LinearGradient(colors: [Theme.surfaceRaised, Theme.surface],
                                         startPoint: .top, endPoint: .bottom))
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                    .strokeBorder(Theme.stroke, lineWidth: 1)
            )
    }
}

struct SectionTitle: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Rectangle().fill(Theme.orange).frame(width: 4, height: 16)
            Text(title)
                .font(Theme.label(17, weight: .heavy))
                .tracking(1.6)
                .foregroundStyle(Theme.textPrimary)
            Spacer()
            if let trailing {
                Text(trailing)
                    .font(Theme.label(12, weight: .semibold))
                    .tracking(1)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.horizontal, 4)
    }
}

struct ScreenHeader: View {
    let title: String
    let subtitle: String

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(Theme.display(40))
                .foregroundStyle(Theme.textPrimary)
            Text(subtitle.uppercased())
                .font(Theme.label(13, weight: .heavy))
                .tracking(2.4)
                .foregroundStyle(Theme.orange)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Big filled button (primary) or outlined button (secondary).
struct PillButtonStyle: ButtonStyle {
    var filled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Theme.label(15, weight: .heavy))
            .tracking(1.4)
            .foregroundStyle(filled ? Color.black : Theme.orange)
            .padding(.horizontal, 20)
            .frame(minHeight: 50)
            .frame(maxWidth: .infinity)
            .background(
                Capsule().fill(filled ? AnyShapeStyle(Theme.orangeGradient) : AnyShapeStyle(Color.clear))
            )
            .overlay(Capsule().strokeBorder(Theme.orange, lineWidth: filled ? 0 : 2))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.85 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Bluetooth rune drawn as a path (SF Symbols has no Bluetooth logo).
struct BluetoothGlyph: Shape {
    func path(in rect: CGRect) -> Path {
        let w = rect.width, h = rect.height
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * w, y: rect.minY + y * h) }
        var path = Path()
        path.move(to: p(0.22, 0.30))
        path.addLine(to: p(0.76, 0.70))
        path.addLine(to: p(0.50, 0.92))
        path.addLine(to: p(0.50, 0.08))
        path.addLine(to: p(0.76, 0.30))
        path.addLine(to: p(0.22, 0.70))
        return path
    }
}

struct StatusDot: View {
    let color: Color
    var pulsing = false
    @State private var animate = false

    var body: some View {
        ZStack {
            if pulsing {
                Circle()
                    .fill(color.opacity(0.35))
                    .frame(width: 18, height: 18)
                    .scaleEffect(animate ? 1.4 : 0.6)
                    .opacity(animate ? 0 : 1)
            }
            Circle().fill(color).frame(width: 8, height: 8)
        }
        .frame(width: 18, height: 18)
        .onAppear { startIfNeeded() }
        .onChange(of: pulsing) { _, _ in startIfNeeded() }
    }

    private func startIfNeeded() {
        animate = false
        guard pulsing else { return }
        withAnimation(.easeOut(duration: 1.2).repeatForever(autoreverses: false)) { animate = true }
    }
}
