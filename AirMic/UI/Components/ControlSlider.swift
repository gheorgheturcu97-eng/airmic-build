import SwiftUI
import UIKit

/// Large, touch-friendly slider with a big numeric readout.
/// Bipolar sliders (EQ) fill from the centre (0 dB) outwards.
struct ControlSlider: View {
    let title: String
    let icon: String
    let value: Float
    let range: ClosedRange<Float>
    var bipolar = false
    var step: Float = 0.5
    var haptics = true
    let format: (Float) -> String
    let onChange: (Float) -> Void

    @State private var dragging = false
    private let thumb: CGFloat = 30

    private var span: Float { range.upperBound - range.lowerBound }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Image(systemName: icon)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(Theme.orange)
                    .frame(width: 22)
                Text(title)
                    .font(Theme.label(15, weight: .heavy))
                    .tracking(1.3)
                    .foregroundStyle(Theme.textPrimary)
                Spacer()
                Text(format(value))
                    .font(Theme.display(26))
                    .monospacedDigit()
                    .foregroundStyle(dragging ? Theme.orange : Theme.textPrimary)
                    .contentTransition(.numericText())
                    .animation(.snappy(duration: 0.15), value: value)
            }

            GeometryReader { geo in
                let usable = max(1, geo.size.width - thumb)
                let frac = CGFloat((value - range.lowerBound) / span)
                let zero = bipolar ? CGFloat((0 - range.lowerBound) / span) : 0
                let x0 = min(frac, zero) * usable + thumb / 2
                let x1 = max(frac, zero) * usable + thumb / 2

                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.09))
                        .frame(height: 8)
                        .padding(.horizontal, thumb / 2)
                    Capsule()
                        .fill(Theme.orangeGradient)
                        .frame(width: max(0, x1 - x0), height: 8)
                        .offset(x: x0)
                    if bipolar {
                        Rectangle()
                            .fill(Color.white.opacity(0.45))
                            .frame(width: 2, height: 16)
                            .offset(x: zero * usable + thumb / 2 - 1)
                    }
                    Circle()
                        .fill(Color.white)
                        .frame(width: thumb, height: thumb)
                        .overlay(Circle().fill(Theme.orange).frame(width: 10, height: 10))
                        .shadow(color: Theme.orange.opacity(dragging ? 0.9 : 0.3), radius: dragging ? 12 : 4)
                        .scaleEffect(dragging ? 1.12 : 1)
                        .offset(x: frac * usable)
                        .animation(.spring(response: 0.2, dampingFraction: 0.7), value: dragging)
                }
                .frame(height: geo.size.height)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { g in
                            dragging = true
                            let f = Float(min(max((g.location.x - thumb / 2) / usable, 0), 1))
                            update(range.lowerBound + f * span)
                        }
                        .onEnded { _ in dragging = false }
                )
            }
            .frame(height: 34)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(format(value))
        .accessibilityAdjustableAction { direction in
            let delta = max(step, span / 20)
            switch direction {
            case .increment: update(value + delta)
            case .decrement: update(value - delta)
            @unknown default: break
            }
        }
    }

    private func update(_ raw: Float) {
        var v = (raw / step).rounded() * step
        v = min(max(v, range.lowerBound), range.upperBound)
        guard v != value else { return }
        // A small click when crossing the neutral point.
        if haptics && bipolar && (v == 0 || (v > 0) != (value > 0)) {
            UISelectionFeedbackGenerator().selectionChanged()
        }
        onChange(v)
    }
}

enum Formatters {
    static func dB(_ v: Float) -> String {
        let r = (v * 10).rounded() / 10
        if r == 0 { return "0 dB" }
        return String(format: r == r.rounded() ? "%+.0f dB" : "%+.1f dB", r)
    }

    static func percent(_ v: Float) -> String {
        "\(Int((v * 100).rounded()))%"
    }

    static func ms(_ v: Double) -> String {
        "\(Int(v.rounded())) ms"
    }

    static func duration(_ t: TimeInterval) -> String {
        let s = Int(t)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%02d:%02d", m, sec)
    }
}
