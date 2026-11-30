import SwiftUI

@main
struct APIIntelligenceApp: App {
    @StateObject private var app = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(app)
                .preferredColorScheme(app.settings.appearance.colorScheme)
        }
    }
}
