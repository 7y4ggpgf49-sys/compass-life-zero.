import AppIntents
import Foundation

struct ShowPlannerIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Compass planner"
    static var openAppWhenRun: Bool { true }
    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(1,forKey:"compass.shortcut")
        return .result()
    }
}

struct ShowFridayIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Friday"
    static var openAppWhenRun: Bool { true }
    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(2,forKey:"compass.shortcut")
        return .result()
    }
}

struct CompassShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: ShowPlannerIntent(), phrases:["Open my planner in \(.applicationName)"], shortTitle:"Planner", systemImageName:"calendar")
        AppShortcut(intent: ShowFridayIntent(), phrases:["Talk to Friday in \(.applicationName)"], shortTitle:"Friday", systemImageName:"waveform")
    }
}
