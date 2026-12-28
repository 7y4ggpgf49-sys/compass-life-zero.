import AppIntents
import SwiftData
import Foundation

struct CompassQuickCaptureIntent: AppIntent {
    static var title: LocalizedStringResource = "Quick Capture in Compass"
    static var description = IntentDescription("Save a short note or task to a Compass workspace.")
    static var openAppWhenRun = false

    @Parameter(title: "Capture text")
    var text: String

    @Parameter(title: "Workspace", default: "planning")
    var workspace: String

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 2_000,
              CompassModuleCatalog.all.contains(where: { $0.id == workspace }) else {
            throw CompassQuickCaptureError.invalidInput
        }
        let container = try ModelContainer(for: CompassEntry.self)
        let context = ModelContext(container)
        context.insert(CompassEntry(moduleID: workspace, title: "Quick capture",
                                    details: clean, category: "Siri capture"))
        try context.save()
        return .result(dialog: "Saved your capture to Compass \(workspace).")
    }
}

enum CompassQuickCaptureError: LocalizedError {
    case invalidInput
    var errorDescription: String? {
        "Enter up to 2,000 characters and choose a valid Compass workspace."
    }
}

struct CompassAppShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CompassQuickCaptureIntent(),
            phrases: ["Capture a note in \(.applicationName)"],
            shortTitle: "Quick capture",
            systemImageName: "plus.circle"
        )
    }
}
