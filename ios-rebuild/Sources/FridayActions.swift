import Combine
import SwiftData
import Foundation

@MainActor final class FridayActions: ObservableObject {
    private struct Pending {
        let action: SpokenAction
        let taskID: UUID?
        let expires: Date
    }
    private var pending: Pending?
    @Published private(set) var waiting = false

    func cancel() { pending = nil; waiting = false }

    func respond(_ question: String, context: ModelContext, calendar: CompassCalendar) async throws -> String? {
        let input = SpokenAction.normalized(question)
        let reply = input.lowercased()
        let previous = pending
        cancel()
        if ["no","cancel","never mind","nevermind","stop"].contains(reply) {
            return "Cancelled. No changes made."
        }
        let confirmed = ["yes","confirm","yes please","do it","go ahead","yes confirm"].contains(reply)
        if confirmed && previous == nil { return "There’s no pending action to confirm." }
        let command: SpokenAction
        if confirmed, let previous {
            guard previous.expires > Date() else { return "That confirmation expired. Please ask again." }
            command = previous.action
        } else {
            guard let parsed = SpokenAction.parse(question) else { return nil }
            command = parsed
        }
        func review(_ description: String, id: UUID? = nil) -> String {
            pending = Pending(action:command,taskID:id,expires:Date().addingTimeInterval(90))
            waiting = true
            return description + " Say confirm or cancel."
        }
        try Task.checkCancellation()
        let db = ModelContext(context.container)
        switch command {
        case .clarify(let prompt): return prompt
        case .task(let name,let when):
            let open = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { !$0.isComplete }))
            if open.contains(where:{ $0.title.localizedCaseInsensitiveCompare(name) == .orderedSame && Calendar.current.isDate($0.dueDate,inSameDayAs:when) }) {
                return "You already have an open task named \(name) that day. I didn’t add another."
            }
            db.insert(CompassTask(title:name,dueDate:when))
            try db.save()
            return "Added \(name) to Tasks for \(when.formatted(date:.abbreviated,time:.shortened))."
        case .finish(let name):
            let all = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { !$0.isComplete }))
            let matches = all.filter { $0.title.localizedCaseInsensitiveCompare(name) == .orderedSame }
            guard matches.count == 1, let task = matches.first else {
                return matches.isEmpty ? "I couldn’t find that open task. Try its exact title." : "Several tasks have that name. Choose one in Tasks."
            }
            guard confirmed else { return review("Mark \(task.title) complete?",id:task.id) }
            guard task.id == previous?.taskID else { return "The task changed. Ask again." }
            try TaskProgress.toggle(task,context:db)
            return "Completed \(task.title)."
        case .reminder(let name,let when):
            guard when > .now else { return "That time has passed. Please choose a new time." }
            guard confirmed else { return review("Add an Apple reminder to \(name) for \(when.formatted())?") }
            try await calendar.saveReminder(title:name,due:when)
            return "Saved in Apple Reminders for \(when.formatted())."
        case .event(let name,let when,let minutes):
            guard when > .now else { return "That time has passed. Please choose a new time." }
            guard confirmed else { return review("Add \(name) to Calendar for \(when.formatted()), lasting \(minutes) minutes?") }
            let end = when.addingTimeInterval(Double(minutes) * 60)
            guard await calendar.add(name,start:when,end:end) else { return calendar.message }
            return "Saved \(name) to Calendar for \(when.formatted())."
        }
    }
}
