import SwiftData
import Foundation

@MainActor enum LocalActions {
    static func answer(_ intent: LocalIntent, in context: ModelContext) throws -> String {
        let db = ModelContext(context.container)
        let response: String
        switch intent {
        case .today:
            let items = try context.fetch(FetchDescriptor<CompassTask>(sortBy: [SortDescriptor(\CompassTask.dueDate)]))
            let end = Calendar.current.date(byAdding: .day,value: 1,to: Calendar.current.startOfDay(for: Date())) ?? Date()
            let open = items.filter { !$0.isComplete && $0.dueDate < end }
            return open.isEmpty ? "No open Compass tasks due through today." :
                "\(open.count) tasks due through today\n" + open.map { $0.dueDate.formatted(date: .abbreviated,time: .shortened) + "  " + $0.title }.joined(separator:"\n")
        case .tasks(let names,let tomorrow):
            let date = Calendar.current.date(byAdding: .day,value: tomorrow ? 1 : 0,to: Date()) ?? Date()
            for name in names { db.insert(CompassTask(title:name,dueDate:date)) }
            response = "Saved for \(date.formatted())\n" + names.joined(separator:"\n")
        case .goal(let title):
            db.insert(CompassGoal(title:title))
            response = "Goal saved. " + title
        case .memory(let note):
            db.insert(CompassMemory(title:String(note.prefix(48)),content:note))
            response = "Saved in Memory."
        case .update(let title, let action):
            let all = try db.fetch(FetchDescriptor<CompassTask>())
            let matches = all.filter { $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame }
            guard matches.count == 1, let task = matches.first else {
                return matches.isEmpty ? "No exact task match. Open Tasks to check the title." : "Several tasks have this name. Choose one in Tasks."
            }
            if action == "tomorrow" {
                let cal = Calendar.current
                let tomorrow = cal.date(byAdding: .day, value: 1, to: Date.now) ?? .now
                task.dueDate = cal.date(bySettingHour: cal.component(.hour, from: task.dueDate), minute: cal.component(.minute, from: task.dueDate), second: 0, of: tomorrow) ?? tomorrow
                response = "Moved \(task.title) to \(task.dueDate.formatted())."
            } else {
                task.isComplete = action == "complete"
                response = (task.isComplete ? "Completed " : "Reopened ") + task.title
            }
            task.updatedAt = .now
        case .help:
            return "Try Add task buy groceries, Add goal learn Swift, or Remember my schedule. Separate up to 30 tasks with a semicolon."
        case .online: return ""
        }
        try db.save()
        return response
    }
}
