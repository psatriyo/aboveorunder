import AppIntents
import SwiftUI

@main
struct AboveOrUnderApp: App {
    @State private var model = LimitsModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-widgetGallery") {
                WidgetGallery()
            } else {
                LimitsView(model: model)
            }
            #else
            LimitsView(model: model)
            #endif
        }
        // The widget and Shortcuts can change the numbers while the app is in the background.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.reload() }
        }
    }
}

struct UsageShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SetUsageIntent(),
            phrases: ["Update usage in \(.applicationName)"],
            shortTitle: "Update usage",
            systemImageName: "gauge.with.needle"
        )
    }
}
