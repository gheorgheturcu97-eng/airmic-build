import SwiftUI

@main
struct AirMicApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environmentObject(model.meter)
                .preferredColorScheme(.dark)
                .tint(Theme.orange)
        }
        .onChange(of: scenePhase) { _, phase in
            // The user may have paired a speaker in iOS Settings meanwhile.
            if phase == .active { model.refreshRoute() }
        }
    }
}
