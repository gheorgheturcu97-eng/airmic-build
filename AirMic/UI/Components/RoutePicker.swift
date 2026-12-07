import AVKit
import SwiftUI

/// The system audio-output picker (AVRoutePickerView). This is the only
/// public way for an app to let the user choose a Bluetooth speaker.
struct SystemRoutePicker: UIViewRepresentable {
    var tint: UIColor = .clear

    func makeUIView(context: Context) -> AVRoutePickerView {
        let view = FullBleedRoutePickerView()
        view.prioritizesVideoDevices = false
        view.tintColor = tint
        view.activeTintColor = tint
        view.backgroundColor = .clear
        return view
    }

    func updateUIView(_ view: AVRoutePickerView, context: Context) {
        view.tintColor = tint
        view.activeTintColor = tint
    }
}

/// Stretches the picker's internal button over the whole view so the entire
/// styled area underneath is tappable.
final class FullBleedRoutePickerView: AVRoutePickerView {
    override func layoutSubviews() {
        super.layoutSubviews()
        for case let button as UIButton in subviews { button.frame = bounds }
    }
}

/// A styled button that opens the iOS audio route picker. The real
/// AVRoutePickerView sits on top (transparent) and receives the tap, so the
/// system sheet opens exactly as Apple intends — no private API.
struct RoutePickerButton<Label: View>: View {
    @ViewBuilder var label: Label

    var body: some View {
        label
            .overlay(
                SystemRoutePicker()
                    .accessibilityLabel("Choose audio output")
            )
            .contentShape(Rectangle())
    }
}
