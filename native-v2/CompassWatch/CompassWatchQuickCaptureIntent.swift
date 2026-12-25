import AppIntents
import WatchConnectivity

struct CompassWatchQuickCaptureIntent: AppIntent {
    static var title: LocalizedStringResource = "Capture a Compass note"
    static var description = IntentDescription("Send a dictated note to your Compass iPhone app.")
    static var openAppWhenRun = false

    @Parameter(title: "Note")
    var note: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let clean = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        guard !clean.isEmpty else {
            return .result(dialog: "I need a note to save.")
        }
        if WCSession.isSupported() {
            WCSession.default.transferUserInfo([
                "action": "quick_capture",
                "text": clean,
                "createdAt": Date().timeIntervalSince1970
            ])
        }
        return .result(dialog: "Your note is queued for Compass.")
    }
}

struct CompassWatchShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CompassWatchQuickCaptureIntent(),
            phrases: [
                "Capture a note in \\(.applicationName)",
                "Send a note to \\(.applicationName)"
            ],
            shortTitle: "Quick Capture",
            systemImageName: "mic"
        )
    }
}
