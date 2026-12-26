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
    private var draftPlan: (plan:ActionPlan,expires:Date)?
    @Published private(set) var waiting = false

    func cancel() { pending = nil; draftPlan = nil; waiting = false }

    func respond(_ question: String, context: ModelContext, calendar: CompassCalendar, backend: CompassBackend?) async throws -> String? {
        let input = SpokenAction.normalized(question)
        let reply = input.lowercased()
        let previous = pending
        let plan = draftPlan
        cancel()
        if ["no","cancel","never mind","nevermind","stop"].contains(reply) {
            return "Cancelled. No changes made."
        }
        let confirmed = ["yes","confirm","yes please","do it","go ahead","yes confirm"].contains(reply)
        let db = ModelContext(context.container)
        if confirmed, let plan {
            try Task.checkCancellation()
            guard plan.expires > Date() else { return "That plan expired. Ask for another." }
            return try plan.plan.apply(db)
        }
        if confirmed && previous == nil { return "There’s no pending action to confirm." }
        let command: SpokenAction
        if confirmed, let previous {
            guard previous.expires > Date() else { return "That confirmation expired. Please ask again." }
            command = previous.action
        } else {
            if let local = try LocalBrief.answer(reply,db:db) { return local }
            if let prefix = ["make a plan to ","create a plan to ","break down ","plan a project to "].first(where:reply.hasPrefix) {
                let topic = String(input.dropFirst(prefix.count))
                guard let backend else { return "Connect AI for a custom plan, or choose a template in Routines." }
                let proposal = try await ActionPlan.generate(topic,backend:backend)
                try Task.checkCancellation()
                draftPlan = (proposal,Date().addingTimeInterval(120))
                waiting = true
                return proposal.preview + " Say confirm or cancel."
            }
            guard let parsed = VoiceJournal.parse(input) ?? SpokenAction.parse(question) else { return nil }
            command = parsed
        }
        func review(_ description: String, id: UUID? = nil) -> String {
            pending = Pending(action:command,taskID:id,expires:Date().addingTimeInterval(90))
            waiting = true
            return description + " Say confirm or cancel."
        }
        try Task.checkCancellation()
        switch command {
        case .record(let label,let amount,let note):
            let money = label == "Income" || label == "Expense"
            let value = money ? (Decimal(amount)/100).formatted(.currency(code:"USD")) : String(amount)
            guard confirmed else { return review("Log " + label + " · " + value + " " + note + " for today?") }
            db.insert(DailyRecord(label,note,amount))
            try db.save()
            return "Logged " + value + " in " + label + "."
        case .move(let title,let when):
            let open = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { !$0.isComplete }))
            let matches = open.filter { $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame }
            guard matches.count == 1, let task = matches.first else { return "Choose one matching task in Planner." }
            guard confirmed else { return review("Move " + task.title + " to " + when.formatted() + "?",id:task.id) }
            guard when > Date(), previous?.taskID == task.id else { return "The task or time changed. Ask again." }
            task.dueDate = when
            task.updatedAt = .now
            try db.save()
            return "Moved " + task.title + " to " + when.formatted() + "."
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
