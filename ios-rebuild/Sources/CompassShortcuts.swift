import AppIntents
import Foundation
import Combine
import SwiftData
import UIKit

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
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @MainActor func perform() async throws -> some IntentResult {
        FridayShortcutInbox.shared.offer(.listen)
        return .result()
    }
}

/// Foreground-only handoff. The locked root contains no AssistantScreen, so a
/// shortcut can neither read records nor write them while Compass is locked.
@MainActor final class FridayShortcutInbox: ObservableObject {
    static let shared = FridayShortcutInbox()
    enum Command {
        case listen, nextTask, habits, review, task(String), wrist(String)
        case habit(String), priority(String), sequence(String), approvedWater(Int, Date)
    }
    private var command: Command?
    var wantsVoice:Bool {
        if case .listen? = command { return expires > Date() }
        return false
    }
    func cancelVoice() { if wantsVoice { command = nil } }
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

struct FridayCheckInIntent: AppIntent {
    static var title: LocalizedStringResource = "Check in for a Compass habit"
    static var openAppWhenRun: Bool { true }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @Parameter(title: "Habit name") var habit: String
    @MainActor func perform() async throws -> some IntentResult {
        FridayShortcutInbox.shared.offer(.habit(habit))
        return .result()
    }
}

struct FridayPriorityIntent: AppIntent {
    static var title: LocalizedStringResource = "Set high priority for a Compass task"
    static var openAppWhenRun: Bool { true }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @Parameter(title: "Task name") var taskName: String
    @MainActor func perform() async throws -> some IntentResult {
        FridayShortcutInbox.shared.offer(.priority(taskName))
        return .result()
    }
}

struct FridaySequenceIntent: AppIntent {
    static var title: LocalizedStringResource = "Review multiple Compass actions"
    static var openAppWhenRun: Bool { true }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @Parameter(title: "Actions separated by then") var steps: String
    @MainActor func perform() async throws -> some IntentResult {
        FridayShortcutInbox.shared.offer(.sequence(steps))
        return .result()
    }
}

struct FridayWaterIntent: AppIntent {
    static var title: LocalizedStringResource = "Log water in Compass"
    static var openAppWhenRun: Bool { true }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @Parameter(title: "Ounces of water") var ounces: Int

    private struct InvalidAmount: LocalizedError {
        var errorDescription: String? { "Use between 1 and 128 ounces." }
    }

    @MainActor func perform() async throws -> some IntentResult {
        let amount = ounces
        guard (1...128).contains(amount) else { throw InvalidAmount() }
        let date = Date()
        try await requestConfirmation(result: .result(dialog: "Log \(amount) ounces of water for today after you unlock Compass?"))
        try Task.checkCancellation()
        FridayShortcutInbox.shared.offer(.approvedWater(amount, date))
        return .result()
    }
}

struct CompassShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: FridayNextTaskIntent(), phrases:["Read my next task in \(.applicationName)"], shortTitle:"Next task", systemImageName:"checklist")
        AppShortcut(intent: FridayHabitIntent(), phrases:["Read my open habits in \(.applicationName)"], shortTitle:"Open habits", systemImageName:"list.bullet")
        AppShortcut(intent: FridayDayIntent(), phrases:["Read my day review in \(.applicationName)"], shortTitle:"Day review", systemImageName:"sun.horizon")
        AppShortcut(intent: FridayTaskIntent(), phrases:["Add a task in \(.applicationName)"], shortTitle:"Add task", systemImageName:"plus.circle")
        AppShortcut(intent: FridayCheckInIntent(), phrases: ["Check in for a habit in \(.applicationName)"], shortTitle: "Check in", systemImageName: "checkmark.circle")
        AppShortcut(intent: FridayPriorityIntent(), phrases: ["Prioritize a task in \(.applicationName)"], shortTitle: "Prioritize task", systemImageName: "flag")
        AppShortcut(intent: FridaySequenceIntent(), phrases: ["Run actions in \(.applicationName)"], shortTitle: "Run actions", systemImageName: "list.number")
        AppShortcut(intent: FridayWaterIntent(), phrases: ["Log water in \(.applicationName)"], shortTitle: "Log water", systemImageName: "drop")
        AppShortcut(intent: ShowPlannerIntent(), phrases:["Open my planner in \(.applicationName)"], shortTitle:"Planner", systemImageName:"calendar")
        AppShortcut(intent: ShowFridayIntent(), phrases:["Talk to Friday in \(.applicationName)", "Start Friday in \(.applicationName)", "Wake up Friday in \(.applicationName)"], shortTitle:"Friday", systemImageName:"waveform")
    }
}

/// Can be repeated by Shortcuts without launching Compass. Deliberately has
/// no container, voice session, provider credentials or tool dispatch.
struct FridayDeviceQuestionIntent: AppIntent {
    static var title: LocalizedStringResource = "Ask Friday on this iPhone"
    static var description = IntentDescription("Answer a general question with Apple Intelligence. Optionally pass the previous reply for a follow-up. Does not access your Compass records.")
    static var openAppWhenRun: Bool { false }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @Parameter(title:"Question") var question: String
    @Parameter(title:"Previous reply") var prior: String?

    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        guard CompassIntelligence.available, CompassIntelligence.localFirst(question) else {
            return .result(value: "Unavailable", dialog: "This shortcut needs Apple Intelligence and a question that does not require live information.")
        }
        let history = prior.map { [["role":"assistant","content":String($0.prefix(350))]] } ?? []
        let answer = try await CompassIntelligence.reply(question, history:history)
        try Task.checkCancellation()
        return .result(value:answer,dialog:"\(answer)")
    }
}

/// A short-lived conversation for repeated authenticated Shortcut calls.
/// It never reads app records and is discarded when iOS evicts the process.
private actor FridayShortcutContext {
    static let shared = FridayShortcutContext()
    private var rows: [[String:String]] = []
    private var generation = UUID()
    private var expiry: Task<Void,Never>?
    private var expiresAt = Date.distantPast
    private var busy = false

    func clear() {
        generation = UUID()
        expiry?.cancel()
        expiry = nil
        rows.removeAll()
    }

    func reply(_ question:String) async throws -> String {
        if ["end conversation","clear conversation","stop listening"].contains(question.lowercased().trimmingCharacters(in:.punctuationCharacters)) {
            clear()
            return "Conversation cleared."
        }
        guard !busy else { return "Wait for the last reply before asking again." }
        if expiresAt <= Date() { clear() }
        guard CompassIntelligence.available, CompassIntelligence.localFirst(question) else {
            return "Ask a general question on an iPhone with Apple Intelligence. Live information is unavailable."
        }
        let ticket = generation
        busy = true
        defer { busy = false }
        let answer = try await CompassIntelligence.reply(question,history:rows)
        try Task.checkCancellation()
        guard generation == ticket else { throw CancellationError() }
        rows += [["role":"user","content":question],["role":"assistant","content":answer]]
        rows = Array(rows.suffix(4))
        expiresAt = Date().addingTimeInterval(120)
        expiry?.cancel()
        expiry = Task {
            do { try await Task.sleep(for:.seconds(120)) } catch { return }
            if !Task.isCancelled { clear() }
        }
        return answer
    }
}

struct FridayConversationIntent: AppIntent {
    static var title: LocalizedStringResource = "Continue Friday on device"
    static var description = IntentDescription("Use repeatedly in Shortcuts. Keeps two previous general Q&A turns in memory for up to two minutes of inactivity. Say end conversation to clear them. Requires Apple Intelligence.")
    static var openAppWhenRun: Bool { false }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @Parameter(title:"Question or end conversation") var question: String
    func perform() async throws -> some IntentResult & ProvidesDialog & ReturnsValue<String> {
        let response = try await FridayShortcutContext.shared.reply(question)
        return .result(value:response, dialog:"\(response)")
    }
}

/// User-invoked, authenticated, finite work. Voice capture belongs to Shortcuts.
struct FridayQuickRequestIntent: AppIntent {
    static var title: LocalizedStringResource = "Friday quick request"
    static var description = IntentDescription("Ask for your next task or habits, or confirm a new task without opening Compass. Enable in Compass settings first.")
    static var openAppWhenRun: Bool { false }
    static var authenticationPolicy: IntentAuthenticationPolicy { .requiresLocalDeviceAuthentication }
    @Parameter(title:"Request",requestValueDialog:"What should Friday do?") var request: String

    @MainActor private var authorized:Bool {
        UserDefaults.standard.bool(forKey:"friday.shortcut.private") && UIApplication.shared.isProtectedDataAvailable
    }
    @MainActor func perform() async throws -> some IntentResult & ProvidesDialog {
        guard authorized else { return .result(dialog:"Unlock your iPhone and enable quick requests under Start Friday outside Compass in Settings.") }
        let input = SpokenAction.normalized(request)
        guard !input.isEmpty, input.count <= 400 else { return .result(dialog:"Use one short request.") }
        let container = try CompassRebuiltApp.store.get()
        let key = input.lowercased()
        let aliases = ["read my next task":"next task","read my habits":"show my habits","my day":"review my day"]
        if let answer = try LocalBrief.answer(aliases[key] ?? key,db:ModelContext(container)) {
            let spoken = String(answer.prefix(600))
            return .result(dialog:"\(spoken)")
        }
        if (key.hasPrefix("add task ") || key.hasPrefix("create task ")), !key.contains(" then "),
           case .task(let title,let date)? = SpokenAction.parse(input) {
            let due = date <= Date() ? Date().addingTimeInterval(3600) : date
            let batch = try FridayBatch(commands:[.task(title,due)],in:container)
            let when = due.formatted(date:.abbreviated,time:.shortened)
            try await requestConfirmation(result:.result(dialog:"Save \(title) to Compass for \(when)?"))
            try Task.checkCancellation()
            guard authorized else { return .result(dialog:"Access changed. Nothing saved.") }
            let saved = try batch.apply(in:container)
            return .result(dialog:"\(saved)")
        }
        return .result(dialog:"Try next task, show my habits, review my day, or add task Call Sam tomorrow at noon. For a conversation, say Start Friday in Compass.")
    }
}
