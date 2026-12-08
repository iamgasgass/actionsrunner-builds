import SwiftUI
import SwiftData

@main
struct LiquidGPTApp: App {
    @State private var settings = AppSettings()

    var body: some Scene {
        WindowGroup {
            RootContentView(settings: settings)
                .preferredColorScheme(settings.preferredColorScheme)
        }
        .modelContainer(for: [ChatThread.self, ChatMessage.self])
    }
}
