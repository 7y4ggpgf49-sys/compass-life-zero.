import AppIntents
import Foundation
import Combine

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

/// Foreground-only handoff. The locked root contains no AssistantScreen, so a
/// shortcut can neither read records nor write them while Compass is locked.
@MainActor final class FridayShortcutInbox: ObservableObject {
    static let shared = FridayShortcutInbox()
    enum Command {
        case nextTask, habits, review, task(String)
    }
    private var command: Command?
    private var expires = Date.distantPast
    @Published private(set) var version = UUID()
    func offer(_ intent:Command) {
        command = intent
        expires = Date().addingTimeInterval(60)
        version = UUID()
        UserDefaults.standard.set(2,forKey:"compass.shortcut")
    }
    func consume() -> Command? {
        defer { command = nil }
        guard expires > Date() else { return nil }
        return command
    }
}

struct FridayNextTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Read next Compass task aloud"
    static var openAppWhenRun: Bool { true }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @MainActor func perform() async throws -> some IntentResult {
        FridayShortcutInbox.shared.offer(.nextTask)
        return .result()
    }
}

struct FridayHabitIntent: AppIntent {
    static var title: LocalizedStringResource = "Read open Compass habits aloud"
    static var openAppWhenRun: Bool { true }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @MainActor func perform() async throws -> some IntentResult {
        FridayShortcutInbox.shared.offer(.habits)
        return .result()
    }
}

struct FridayDayIntent: AppIntent {
    static var title: LocalizedStringResource = "Read Compass day review aloud"
    static var openAppWhenRun: Bool { true }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @MainActor func perform() async throws -> some IntentResult {
        FridayShortcutInbox.shared.offer(.review)
        return .result()
    }
}

struct FridayTaskIntent: AppIntent {
    static var title: LocalizedStringResource = "Propose a Compass task"
    static var openAppWhenRun: Bool { true }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @Parameter(title:"Task title") var taskName: String
    @MainActor func perform() async throws -> some IntentResult {
        FridayShortcutInbox.shared.offer(.task(taskName))
        return .result()
    }
}

struct CompassShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: FridayNextTaskIntent(), phrases:["Read my next task in \(.applicationName)"], shortTitle:"Next task", systemImageName:"checklist")
        AppShortcut(intent: FridayHabitIntent(), phrases:["Read my open habits in \(.applicationName)"], shortTitle:"Open habits", systemImageName:"list.bullet")
        AppShortcut(intent: FridayDayIntent(), phrases:["Read my day review in \(.applicationName)"], shortTitle:"Day review", systemImageName:"sun.horizon")
        AppShortcut(intent: FridayTaskIntent(), phrases:["Add a task in \(.applicationName)"], shortTitle:"Add task", systemImageName:"plus.circle")
        AppShortcut(intent: ShowPlannerIntent(), phrases:["Open my planner in \(.applicationName)"], shortTitle:"Planner", systemImageName:"calendar")
        AppShortcut(intent: ShowFridayIntent(), phrases:["Talk to Friday in \(.applicationName)"], shortTitle:"Friday", systemImageName:"waveform")
    }
}
