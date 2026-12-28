import SwiftData
import Foundation

@MainActor enum LocalActions {
    static func answer(_ intent: LocalIntent, in context: ModelContext, calendar: CompassCalendar) async throws -> String {
        switch intent {
        case .today: return try await agenda(.today, in: context, calendar: calendar)
        case .agenda(let period): return try await agenda(period, in: context, calendar: calendar)
        case .reminders(let period):
            guard let range = period.interval() else { return "Could not determine those dates." }
            do {
                let entries = try await calendar.reminders(in: range)
                return header(range) + "\n" + (entries.isEmpty ? "No open Apple reminders due." :
                    entries.map { $0.display }.joined(separator: "\n"))
            } catch { return "Apple Reminders unavailable. " + error.localizedDescription }
        default: return try apply(intent, in: context)
        }
    }

    private static func header(_ range: DateInterval) -> String {
        let end = range.end.addingTimeInterval(-1)
        let first = range.start.formatted(date: .long, time: .omitted)
        return Calendar.current.isDate(range.start, inSameDayAs: end) ? first :
            first + " – " + end.formatted(date: .long, time: .omitted)
    }

    private static func agenda(_ period: AgendaPeriod, in context: ModelContext, calendar: CompassCalendar) async throws -> String {
        guard let range = period.interval() else { return "Could not determine those dates." }
        var lines = [header(range)]
        do {
            let events = try await calendar.events(in: range)
            if events.isEmpty { lines.append("No Apple Calendar events.") }
            for event in events {
                let time = event.startDate.formatted(date: .abbreviated, time: event.isAllDay ? .omitted : .shortened)
                let span = event.isAllDay ? "all day" : "until " + event.endDate.formatted(date: .abbreviated, time: .shortened)
                lines.append("\(time) \(span) · \(event.title ?? "Untitled event")")
            }
        } catch {
            lines.append("Apple Calendar unavailable. " + error.localizedDescription)
        }
        let start = period == .tomorrow ? range.start : Date.distantPast
        let end = range.end
        let open = try context.fetch(FetchDescriptor<CompassTask>(
            predicate: #Predicate { !$0.isComplete && $0.dueDate >= start && $0.dueDate < end },
            sortBy: [SortDescriptor(\CompassTask.dueDate)]))
        let label = period == .tomorrow ? "Compass tasks" : "Compass tasks including overdue"
        lines.append("\(label) · \(open.count)")
        lines += open.map { $0.dueDate.formatted(date: .abbreviated, time: .shortened) + "  " + $0.title }
        return lines.joined(separator: "\n")
    }

    private static func apply(_ intent: LocalIntent, in context: ModelContext) throws -> String {
        let db = ModelContext(context.container)
        let response: String
        switch intent {
        case .tasks(let names,let tomorrow):
            let date = Calendar.current.date(byAdding: .day,value: tomorrow ? 1 : 0,to: Date()) ?? Date()
            for name in names { db.insert(CompassTask(title:name,dueDate:date)) }
            response = "Saved for \(date.formatted())\n" + names.joined(separator:"\n")
        case .goal(let title):
            db.insert(CompassGoal(title:title))
            response = "Goal saved. " + title
        case .recall(let query):
            guard !query.isEmpty else { return "Try Recall followed by a topic." }
            let records = try db.fetch(FetchDescriptor<CompassMemory>(sortBy: [SortDescriptor(\CompassMemory.updatedAt, order: .reverse)]))
            let results = records.filter { ($0.title + " " + $0.content).localizedCaseInsensitiveContains(query) }
            if results.isEmpty { return "No matching saved memories." }
            return results.prefix(5).map { $0.title + " — " + $0.content }.joined(separator: "\n")
        case .memory(let note):
            if try db.fetch(FetchDescriptor<CompassMemory>()).contains(where: {
                $0.content.localizedCaseInsensitiveCompare(note) == .orderedSame
            }) { return "Already saved in Memory." }
            db.insert(CompassMemory(title:String(note.prefix(48)),content:note))
            response = "Saved in Memory."
        case .help:
            return "Try Add task buy groceries, Add goal learn Swift, or Remember my schedule. Separate up to 30 tasks with a semicolon."
        case .online, .today, .agenda, .reminders: return "Use a supported local command."
        }
        try db.save()
        return response
    }
}
