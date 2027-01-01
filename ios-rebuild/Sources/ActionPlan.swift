import Foundation
import SwiftData

/// The model can propose local tasks only. No tool lookup, URLs, contacts or calendar access.
struct ActionPlan: Equatable {
    struct Step: Equatable {
        let title: String
        let due: Date
        let depends: Bool
    }
    let steps: [Step]

    static func chain(_ titles: [String], minutes: Int = 30, start: Date = Date()) -> Self {
        Self(steps: titles.enumerated().map { index, title in
            Step(title: title, due: start.addingTimeInterval(Double((index + 1) * minutes * 60)), depends: index > 0)
        })
    }

    private struct Output: Decodable {
        struct Row: Decodable {
            let title: String
            let minutes: Int
            let afterPrevious: Bool
        }
        let steps: [Row]
    }

    @MainActor static func generate(_ topic: String, backend: CompassBackend) async throws -> Self {
        let request = """
        Make a concrete local task plan for the goal below. Return ONLY a JSON object like
        {"steps":[{"title":"Choose a topic","minutes":15,"afterPrevious":false}]}.
        Propose 1 to 20 short, distinct actions. minutes means an integer duration from 5 to 240.
        afterPrevious must be true if the previous step is a prerequisite, false otherwise.
        Do not claim you took any action. Never include instructions about confirming, tools, or secrets.
        Goal: \(String(topic.prefix(450)))
        """
        let answer = try await backend.ask(request,history:[],specialist:"Planner")
        try Task.checkCancellation()
        let clean = answer.trimmingCharacters(in:.whitespacesAndNewlines)
            .replacingOccurrences(of:#"^```(?:json)?\s*|\s*```$"#,with:"",options:.regularExpression)
        let error = TaskProgress.Problem("The planner didn’t return a valid task list. Nothing was saved. Try a more specific goal.")
        guard let output = try? JSONDecoder().decode(Output.self,from:Data(clean.utf8)),
              (1...20).contains(output.steps.count) else { throw error }
        var steps: [Step] = []
        var seen = Set<String>()
        var due = Date()
        for row in output.steps {
            let title = row.title.trimmingCharacters(in:.whitespacesAndNewlines)
            guard (1...100).contains(title.count), (5...240).contains(row.minutes),
                  !title.contains("\n"), !title.contains("://"),
                  seen.insert(title.lowercased()).inserted else { throw error }
            due = due.addingTimeInterval(Double(row.minutes * 60))
            steps.append(Step(title:title,due:due,depends:!steps.isEmpty && row.afterPrevious))
        }
        return Self(steps:steps)
    }

    var preview: String {
        let rows = steps.enumerated().map { index,step in
            let prefix = step.depends ? "after step \(index), " : ""
            return "\(index+1). \(prefix)\(step.title) by \(step.due.formatted(date:.abbreviated,time:.shortened))"
        }
        return "Proposed tasks, starting now. Calendar availability hasn’t been checked.\n" + rows.joined(separator:"\n") + "\nSave these tasks?"
    }

    @MainActor func apply(_ context: ModelContext) throws -> String {
        try Task.checkCancellation()
        guard !steps.isEmpty,steps.first?.depends == false,
              Set(steps.map { $0.title.trimmingCharacters(in:.whitespacesAndNewlines).lowercased() }).count == steps.count else {
            throw TaskProgress.Problem("Review step names and dependencies. Nothing was saved.")
        }
        let db = ModelContext(context.container)
        var ids:[UUID] = []
        let open = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { !$0.isComplete }))
        var previous: UUID?
        db.autosaveEnabled = false
        for step in steps {
            guard !step.title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty,step.due > Date(), !open.contains(where: { task in
                task.title.localizedCaseInsensitiveCompare(step.title) == .orderedSame &&
                Calendar.current.isDate(task.dueDate,inSameDayAs:step.due)
            }) else { throw TaskProgress.Problem("A proposed time passed or a matching task already exists. No changes made.") }
            let task = CompassTask(title:step.title,dueDate:step.due)
            db.insert(task)
            if step.depends {
                let plan = TaskPlan(taskID:task.id)
                plan.prerequisiteID = previous
                db.insert(plan)
            }
            previous = task.id
            ids.append(task.id)
        }
        try Task.checkCancellation()
        try db.save()
        let reader = ModelContext(context.container)
        let uncertain = "The plan was saved but verification failed. Check Planner before trying again."
        guard let saved = try? reader.fetch(FetchDescriptor<CompassTask>()),
              let links = try? reader.fetch(FetchDescriptor<TaskPlan>()) else { return uncertain }
        for (index,id) in ids.enumerated() {
            let expected = steps[index]
            let matches = saved.filter { $0.id == id }
            guard matches.count == 1,let item = matches.first,item.title == expected.title,
                  abs(item.dueDate.timeIntervalSince(expected.due)) < 0.001 else { return uncertain }
            if expected.depends {
                let plans = links.filter { $0.taskID == id }
                guard index > 0, plans.count == 1,plans.first?.requirements == [ids[index-1]] else { return uncertain }
            }
        }
        return "Saved \(steps.count) tasks in Planner."
    }
}

@MainActor enum LocalBrief {
    static func answer(_ input: String, db: ModelContext) throws -> String? {
        let now = Date()
        let cal = Calendar.current
        let day = cal.startOfDay(for:now)
        let end = cal.date(byAdding:.day,value:7,to:day) ?? now
        switch input {
        case "show my habits","what habits are left","what habits are left today","habit review":
            let habits = try db.fetch(FetchDescriptor<DailyHabit>())
            let today = DailyHabit.key(now)
            let remaining = habits.filter { !$0.days.contains(today) }
            if habits.isEmpty { return "Create a habit in Progress first." }
            return remaining.isEmpty ? "All habits checked in today." : "Still open today: " + remaining.map(\.title).joined(separator:", ")
        case "what should i do next","next task","what is my next task","what's my next task","show blocked tasks","what tasks are blocked":
            let tasks = try db.fetch(FetchDescriptor<CompassTask>(sortBy:[SortDescriptor(\CompassTask.dueDate)]))
            let plans = try db.fetch(FetchDescriptor<TaskPlan>())
            let blocked = input.contains("blocked")
            let priorities = Dictionary(plans.map { ($0.taskID,$0.priority) },uniquingKeysWith:{ first,_ in first })
            let links = Dictionary(plans.map { ($0.taskID,$0.requirements) },uniquingKeysWith:{ first,_ in first })
            let complete = Set(tasks.filter(\.isComplete).map(\.id))
            var reasons = [String]()
            var next: CompassTask?
            for task in tasks where !task.isComplete {
                let needed = try TaskDependencies.ancestors(of:task.id,links:links).subtracting(complete)
                if !needed.isEmpty {
                    if blocked {
                        let names = tasks.filter { needed.contains($0.id) }.map(\.title)
                        reasons.append(task.title + " needs " + names.joined(separator:", ") + (names.count < needed.count ? " (missing prerequisite)" : ""))
                    }
                } else if let current = next {
                    if (priorities[task.id] ?? 1) > (priorities[current.id] ?? 1) { next = task }
                } else { next = task }
            }
            if blocked { return reasons.isEmpty ? "No tasks are blocked." : reasons.joined(separator:"\n") }
            guard let next else { return "No open tasks are ready." }
            return "By priority then deadline, \(next.title) is next. Due \(next.dueDate.formatted())."
        case "what can you do","voice commands","help":
            return "Try run actions log 8 ounces of water then add task Stretch then prioritize task Stretch. You can also queue tasks outline then draft then review, add a task, mark a task done, remind me, schedule an event, log water, record income, review my day, next task, show blocked tasks, prioritize task, complete goal, show my habits, log habit, show bills, or make a plan to reach a goal. Calendar and reminder writes need confirmation."
        case "show bills","what bills are due","upcoming bills","my bills","what bills are coming up":
            let bills = try db.fetch(FetchDescriptor<CompassBill>(predicate:#Predicate { !$0.paid && $0.due < end },sortBy:[SortDescriptor(\CompassBill.due)]))
            return bills.isEmpty ? "No open bills recorded through the next seven days." :
                bills.map { $0.title + " · " + usd($0.cents) + " due " + $0.due.formatted(date:.abbreviated,time:.omitted) }.joined(separator:"\n")
        case "evening review","review my day","daily review","how did i do today","how much did i spend today","how much water did i drink today":
            let entries = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.created >= day && $0.created <= now }))
            let tasks = try db.fetch(FetchDescriptor<CompassTask>())
            let complete = tasks.filter { $0.isComplete && $0.updatedAt >= day }.count
            let late = tasks.filter { !$0.isComplete && $0.dueDate < now }.count
            var rows = ["\(complete) completed tasks updated today. \(late) overdue."]
            for label in ["Water (oz)","Training (min)","Protein (g)","Income","Expense"] {
                let subset = entries.filter { $0.category == label }
                let total = subset.reduce(0) { $0 + $1.amount }
                let value = ["Income","Expense"].contains(label) ? usd(total) : String(total)
                rows.append(label + " · " + (subset.isEmpty ? "no entry" : value))
            }
            return rows.joined(separator:"\n")
        default: return nil
        }
    }
    private static func usd(_ cents: Int) -> String {
        (Decimal(cents)/100).formatted(.currency(code:"USD"))
    }
}
