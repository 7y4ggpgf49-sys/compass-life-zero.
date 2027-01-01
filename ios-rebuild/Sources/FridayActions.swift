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
    private var registryAction: (deadline:Date,perform:@MainActor () async throws -> String)?

    func proposeRegistry(_ description:String, perform:@escaping @MainActor () async throws -> String) -> String {
        cancel()
        registryAction = (Date().addingTimeInterval(90),perform)
        waiting = true
        return description + " Say confirm or cancel."
    }
    private var preference: FridayPreference?
    private var batch: FridayBatch?
    private var draftPlan: (plan:ActionPlan,expires:Date)?
    @Published private(set) var waiting = false

    func cancel() { registryAction = nil; preference = nil; batch = nil; pending = nil; draftPlan = nil; if waiting { waiting = false } }

    func proposeLocal(_ commands: [SpokenAction], in container: ModelContainer, listen: Bool) throws -> String {
        cancel()
        let proposal = try FridayBatch(commands: commands, in: container)
        batch = proposal
        waiting = true
        return proposal.preview(listen: listen)
    }

    func proposeTask(_ raw:String, listen:Bool) -> String {
        cancel()
        let title = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        guard (1...120).contains(title.count), !title.contains(where:\.isNewline) else {
            return "Use a single short task title."
        }
        let now = Date()
        let parsed = SpokenAction.parse("Add a task named " + title, now:now)
        if case .clarify(let message)? = parsed { return message }
        guard case .task(let name, let time)? = parsed else { return "Try one task with a clear title." }
        let due = time == now ? now.addingTimeInterval(3600) : time
        pending = Pending(action:.task(name,due),taskID:nil,expires:now.addingTimeInterval(90))
        waiting = true
        let prompt = listen ? "Say confirm or cancel." : "Tap confirm or cancel."
        return "Add \(name) to Compass for \(due.formatted())? " + prompt
    }

    func respond(_ question: String, context: ModelContext, calendar: CompassCalendar, backend: CompassBackend?, allowIndependent: Bool = false) async throws -> String? {
        let input = SpokenAction.normalized(question)
        let reply = input.lowercased()
        let canRun = allowIndependent && !waiting
        if let request = registryAction {
            cancel()
            guard reply == "confirm" else { return "Cancelled. No change made." }
            guard request.deadline > Date() else { return "Confirmation expired. Ask again." }
            try Task.checkCancellation()
            return try await request.perform()
        }
        let previous = pending
        let plan = draftPlan
        let edit = preference
        let reviewed = batch
        if let reviewed, reply == "repeat proposal" { return reviewed.preview(listen: true) }
        if let reviewed, reply == "remove last action" {
            return try proposeLocal(reviewed.droppingLast(), in: context.container, listen: true)
        }
        cancel()
        if ["no","cancel","never mind","nevermind","stop"].contains(reply) {
            return "Cancelled. No changes made."
        }
        let confirmed = ["yes","confirm","yes please","do it","go ahead","yes confirm"].contains(reply)
        let db = ModelContext(context.container)
        func dispatch(_ commands:[SpokenAction]) throws -> String {
            guard canRun, FridayAuthority.current.permits(commands) else {
                return try proposeLocal(commands,in:context.container,listen:true)
            }
            try Task.checkCancellation()
            let execution = try FridayBatch(commands:commands,in:context.container)
            return try execution.apply(in:context.container,independent:true)
        }
        if let edit {
            guard reply == "confirm" else { return "Memory change cancelled." }
            try Task.checkCancellation()
            return try edit.apply(in: db)
        }
        if let reviewed {
            guard reply == "confirm" else { return "Batch cancelled. Say confirm after reviewing the changes to save them." }
            try Task.checkCancellation()
            return try reviewed.apply(in: context.container)
        }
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
            if let change = try FridayPreference.prepare(input, in: db) {
                preference = change
                waiting = true
                let verb = change.existingID == nil ? "Save" : "Replace"
                return "\(verb) \(change.title) with “\(change.value)” in Memory? This can sync with your vault. Say confirm or cancel."
            }
            if let project = FridayAuthority.project(input) {
                guard !project.isEmpty else { return "Try build project Launch with outline then draft then review. Use two to six different short steps." }
                return try dispatch(project)
            }
            if ["scan for problems","check for problems","what is at risk","what's at risk","find schedule conflicts","review task risks"].contains(reply) {
                let issues = try FridayRiskInspection.check(db)
                guard !issues.isEmpty else { return "No task conflicts detected from the recorded estimates and dependencies." }
                return issues.prefix(6).map { $0.reason + ". " + $0.solution }.joined(separator:"\n")
            }
            if ["prioritize urgent tasks","prioritise urgent tasks","prioritize tasks due today","escalate urgent tasks"].contains(reply) {
                let actions = try FridayRiskInspection.priorities(db, today:reply.hasSuffix("today"))
                guard !actions.isEmpty else { return "No unblocked urgent tasks need higher priority." }
                return try dispatch(actions)
            }
            if ["show my goals","read my goals","list my goals"].contains(reply) {
                let open = try db.fetch(FetchDescriptor<CompassGoal>(predicate:#Predicate { !$0.isComplete },sortBy:[SortDescriptor(\.updatedAt,order:.reverse)]))
                return open.isEmpty ? "No open goals." : open.prefix(12).map(\.title).joined(separator:", ")
            }
            if let titles = FridayPlanning.sequence(input) {
                guard !titles.isEmpty else { return "Say queue tasks followed by two to twenty distinct short titles separated by then." }
                let start = Date()
                let proposal = ActionPlan.chain(titles, start: start)
                var commands:[SpokenAction] = []
                for (index, step) in proposal.steps.enumerated() {
                    commands.append(.task(step.title,step.due))
                    if index > 0 { commands.append(.prerequisite(step.title,titles[index-1])) }
                }
                if canRun && FridayAuthority.current.permits(commands) { return try dispatch(commands) }
                draftPlan = (proposal,start.addingTimeInterval(300))
                waiting = true
                return proposal.preview + " Say confirm or cancel."
            }
            if let commands = VoiceJournal.batch(input) {
                return try dispatch(commands)
            }
            if let local = try LocalBrief.answer(reply,db:db) { return local }
            if let prefix = ["make a plan to ","create a plan to ","break down ","plan a project to "].first(where:reply.hasPrefix) {
                let topic = String(input.dropFirst(prefix.count))
                guard let backend else { return "Connect AI for a custom plan, or choose a template in Routines." }
                let proposal = try await ActionPlan.generate(topic,backend:backend)
                try Task.checkCancellation()
                draftPlan = (proposal,Date().addingTimeInterval(300))
                waiting = true
                return proposal.preview + " Say confirm or cancel."
            }
            let now = Date()
            guard let parsed = VoiceJournal.parse(input) ?? SpokenAction.parse(question,now:now) else {
                switch LocalIntent.parse(input) {
                case .goal(let title): return try dispatch([.newGoal(title)])
                case .tasks(let titles,let tomorrow):
                    guard titles.count <= 20, titles.allSatisfy({ $0.count <= 120 }) else { return "Use up to 20 short task names." }
                    let due = tomorrow ? (Calendar.current.date(byAdding:.day,value:1,to:now) ?? now) : now.addingTimeInterval(3600)
                    return try dispatch(titles.map { .task($0,due) })
                default: return nil
                }
            }
            switch parsed {
            case .task(let title,let due):
                return try dispatch([.task(title,due == now ? now.addingTimeInterval(3600) : due)])
            case .rename, .setPriority, .newGoal, .linkGoal, .prerequisite, .newHabit, .draft, .journal, .move, .prioritize:
                return try dispatch([parsed])
            default: command = parsed
            }
        }
        func review(_ description: String, id: UUID? = nil) -> String {
            pending = Pending(action:command,taskID:id,expires:Date().addingTimeInterval(90))
            waiting = true
            return description + " Say confirm or cancel."
        }
        try Task.checkCancellation()
        switch command {
        case .rename, .setPriority, .newGoal, .linkGoal, .prerequisite, .newHabit, .draft, .journal, .prioritize, .move:
            return "Ask again to prepare an updated local action."
        case .checkIn(let name):
            let habits = try db.fetch(FetchDescriptor<DailyHabit>()).filter { $0.title.localizedCaseInsensitiveCompare(name) == .orderedSame }
            guard habits.count == 1, let habit = habits.first else { return "Use the exact name of one habit in Progress." }
            let key = DailyHabit.key(.now)
            guard !habit.days.contains(key) else { return "Already checked in for \(habit.title) today." }
            guard confirmed else { return review("Check in for \(habit.title) today?",id:habit.id) }
            guard previous?.taskID == habit.id else { return "That habit changed. Ask again." }
            let saved = try FridayBatch(commands:[command],in:context.container).apply(in:context.container)
            guard saved.hasPrefix("Saved.") else { return saved }
            let readback = ModelContext(context.container)
            let id = habit.id
            let current = try readback.fetch(FetchDescriptor<DailyHabit>(predicate:#Predicate { $0.id == id }))
            guard current.count == 1,let copy = current.first,copy.days.contains(key) else { return "Check today's habit entry before retrying." }
            return "Checked in for \(copy.title). Your streak is \(copy.streak(asOf: .now)) days."
        case .finishGoal(let name):
            let goals = try db.fetch(FetchDescriptor<CompassGoal>()).filter { !$0.isComplete && $0.title.localizedCaseInsensitiveCompare(name) == .orderedSame }
            guard goals.count == 1, let goal = goals.first else { return "Use the exact name of one open goal." }
            guard confirmed else { return review("Complete \(goal.title) without changing linked tasks?",id:goal.id) }
            guard previous?.taskID == goal.id else { return "That goal changed. Ask again." }
            return try FridayBatch(commands:[command],in:context.container).apply(in:context.container)
        case .record(let label,let amount,let note):
            let money = label == "Income" || label == "Expense"
            let value = money ? (Decimal(amount)/100).formatted(.currency(code:"USD")) : String(amount)
            guard confirmed else { return review("Log " + label + " · " + value + " " + note + " for today?") }
            return try FridayBatch(commands:[command],in:context.container).apply(in:context.container)
        case .clarify(let prompt): return prompt
        case .task:
            guard confirmed else { return try dispatch([command]) }
            return try FridayBatch(commands:[command],in:context.container).apply(in:context.container)
        case .finish(let name):
            let all = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { !$0.isComplete }))
            let matches = all.filter { $0.title.localizedCaseInsensitiveCompare(name) == .orderedSame }
            guard matches.count == 1, let task = matches.first else {
                return matches.isEmpty ? "I couldn’t find that open task. Try its exact title." : "Several tasks have that name. Choose one in Tasks."
            }
            guard confirmed else { return review("Mark \(task.title) complete?",id:task.id) }
            guard task.id == previous?.taskID else { return "The task changed. Ask again." }
            try TaskProgress.toggle(task,context:db)
            let id = task.id
            let reader = ModelContext(context.container)
            let copies = try reader.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { $0.id == id }))
            guard copies.count == 1,copies.first?.isComplete == true else { return "Check task completion before trying again." }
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
