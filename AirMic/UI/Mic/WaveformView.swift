import SwiftUI

/// Scrolling, mirrored level bars driven by the real microphone signal.
/// When the mic is off, a calm idle line is shown instead.
struct WaveformView: View {
    let active: Bool
    @EnvironmentObject private var meter: MeterModel

    var body: some View {
        if active {
            Canvas { ctx, size in
                let values = meter.history
                let n = values.count
                guard n > 0 else { return }
                let slot = size.width / CGFloat(n)
                let barWidth = max(2, slot * 0.58)
                for (i, raw) in values.enumerated() {
                    // Slight curve so normal speech fills the view nicely.
                    let v = CGFloat(pow(Double(raw), 1.4))
                    let h = max(3, v * size.height)
                    let rect = CGRect(x: CGFloat(i) * slot + (slot - barWidth) / 2,
                                      y: (size.height - h) / 2,
                                      width: barWidth, height: h)
                    let age = Double(i) / Double(n)
                    let color = raw > 0.93 ? Theme.danger : Theme.orange
                    ctx.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2),
                             with: .color(color.opacity(0.18 + 0.82 * age)))
                }
            }
            .accessibilityLabel("Live voice level")
        } else {
            TimelineView(.animation(minimumInterval: 1 / 30)) { context in
                Canvas { ctx, size in
                    let n = MeterModel.historyCount
                    let slot = size.width / CGFloat(n)
                    let barWidth = max(2, slot * 0.58)
                    let t = context.date.timeIntervalSinceReferenceDate
                    for i in 0..<n {
                        let phase = Double(i) / Double(n) * .pi * 4 - t * 1.6
                        let h = 3 + CGFloat((sin(phase) + 1) / 2) * 6
                        let rect = CGRect(x: CGFloat(i) * slot + (slot - barWidth) / 2,
                                          y: (size.height - h) / 2, width: barWidth, height: h)
                        ctx.fill(Path(roundedRect: rect, cornerRadius: barWidth / 2),
                                 with: .color(Color.white.opacity(0.14)))
                    }
                }
            }
            .accessibilityHidden(true)
        }
    }
}
