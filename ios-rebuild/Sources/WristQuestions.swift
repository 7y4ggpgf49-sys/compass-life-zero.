#if !PERSONAL_BUILD
import SwiftUI
import SwiftData

@MainActor enum WristQuestions {
    static var unlocked = false
    static var generation = UUID()
    static var busy = false
    static func setUnlocked(_ value:Bool) { generation = UUID(); unlocked = value }
    static var allowed:Bool {
        unlocked && UIApplication.shared.applicationState == .active && UIApplication.shared.isProtectedDataAvailable &&
        UserDefaults.standard.bool(forKey:"watch.friday.questions")
    }
    static func answer(_ text:String) async -> String {
        guard allowed else { return "Unlock Compass on iPhone and enable Watch questions." }
        guard !busy else { return "Finish the previous request first." }
        busy = true
        defer { busy = false }
        let token = generation
        let input = text.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !input.isEmpty && input.utf8.count <= 600 else { return "Ask a short question." }
        if input.lowercased().contains("timer") || input.lowercased().contains("focus") {
            guard let session = FocusClock.shared.model.session else { return "No active focus timer." }
            return session.label + " • \(Int(ceil(session.remaining(Date())/60))) min left" + (session.pausedSeconds == nil ? "" : " • paused")
        }
        if input.lowercased().contains("today") || input.lowercased().contains("task") {
            do {
                let db = ModelContext(try CompassRebuiltApp.store.get())
                let tasks = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { !$0.isComplete }))
                let due = tasks.filter { Calendar.current.isDateInToday($0.dueDate) }.count
                return "\(due) due today. \(tasks.filter { $0.dueDate < Date() }.count) overdue. \(tasks.count) open."
            } catch { return "Task data is unavailable." }
        }
        guard CompassIntelligence.available, CompassIntelligence.localFirst(input) else { return "Try tasks today or focus timer. General questions need Apple Intelligence on iPhone." }
        do {
            let reply = try await CompassIntelligence.reply(input,history:[])
            guard token == generation, allowed else { return "Unlock and ask again." }
            return String(reply.prefix(650))
        } catch { return "On-device reply unavailable. Try again on iPhone." }
    }
}
#endif
