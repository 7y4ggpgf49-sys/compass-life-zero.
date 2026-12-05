import AppIntents
import Foundation

// Opening the app never bypasses its LocalAuthentication gate or web vault passphrase.
struct OpenCompassIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Compass"
    static var description = IntentDescription("Open Compass to its protected dashboard.")
    static var openAppWhenRun: Bool = true
    func perform() async throws -> some IntentResult { .result() }
}

struct CompassShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenCompassIntent(), phrases: ["Open \(.applicationName)", "Start my day with \(.applicationName)"], shortTitle: "Open Compass", systemImageName: "safari")
    }
}
