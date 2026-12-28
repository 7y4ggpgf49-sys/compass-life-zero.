import AppIntents
import WatchConnectivity

struct CompassWatchQuickCaptureIntent: AppIntent {
    static var title: LocalizedStringResource = "Capture a Compass note"
    static var description = IntentDescription("Send a dictated note to your Compass iPhone app.")
    static var openAppWhenRun = true

    @Parameter(title: "Note")
    var note: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let clean = String(note.trimmingCharacters(in: .whitespacesAndNewlines).prefix(500))
        guard !clean.isEmpty else {
            return .result(dialog: "I need a note to save.")
        }
        guard WCSession.isSupported() else {
            return .result(dialog: "Apple Watch connectivity is unavailable.")
        }
        let session = WCSession.default
        guard session.activationState == .activated else {
            session.activate()
            return .result(dialog: "Open Compass on your iPhone and try again.")
        }
        session.transferUserInfo([
            "action": "quick_capture",
            "text": clean,
            "createdAt": Date().timeIntervalSince1970
        ])
        return .result(dialog: "Your note is queued for Compass.")
    }
}

struct CompassWatchShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CompassWatchQuickCaptureIntent(),
            phrases: [
                "Capture a note in \(.applicationName)",
                "Send a note to \(.applicationName)"
            ],
            shortTitle: "Quick Capture",
            systemImageName: "mic"
        )
    }
}
