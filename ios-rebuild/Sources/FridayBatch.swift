import Foundation
import SwiftData

/// Preview in an isolated context. Rebuild in a fresh one at confirmation and
/// require the same target IDs and field values before the single durable save.
@MainActor struct FridayBatch {
    private struct Change: Equatable {
        let line: String
        var id: UUID? = nil
        var priorDate: Date? = nil
        var priorPriority: Int? = nil
        var related: UUID? = nil
        var links: [UUID] = []
    }

    private let receiptID = "friday-run:" + UUID().uuidString
    private let commands: [SpokenAction]
    private let insertIDs: [UUID]
    private let day: String
    private let expires: Date
    private var changes: [Change] = []

    init(commands: [SpokenAction], in container: ModelContainer) throws {
        guard (1...20).contains(commands.count) else {
            throw TaskProgress.Problem("Use two to twenty local actions separated by then. Try log 8 ounces of water then add task Stretch. Run Apple reminders and events separately.")
        }
        self.commands = commands
        insertIDs = commands.map { _ in UUID() }
        let now = Date()
        day = DailyHabit.key(now)
        expires = now.addingTimeInterval(300)
        let preview = ModelContext(container)
        preview.autosaveEnabled = false
        defer { preview.rollback() }
        changes = try stage(in: preview, now: now)
    }

    func droppingLast() -> [SpokenAction] { Array(commands.dropLast()) }

    func preview(listen: Bool) -> String {
        let rows = changes.enumerated().map { "\($0.offset + 1). \($0.element.line)" }.joined(separator: "\n")
        let prompt = listen ? "Say confirm or cancel." : "Tap confirm or cancel."
        return "Review these Compass changes.\n" + rows + "\n" + prompt
    }

    func apply(in container: ModelContainer, independent: Bool = false) throws -> String {
        if independent && !FridayAuthority.current.permits(commands) {
            throw TaskProgress.Problem("Action permissions changed. Nothing was saved.")
        }
        let now = Date()
        guard expires > now, DailyHabit.key(now) == day else { throw TaskProgress.Problem("This proposal expired. Ask again.") }
        let transaction = ModelContext(container)
        transaction.autosaveEnabled = false
        do {
            let run = receiptID
            let receipts = FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.sourceID == run })
            guard try transaction.fetchCount(receipts) == 0 else {
                throw TaskProgress.Problem("This request was already saved. Check the original result before starting another.")
            }
            guard try stage(in: transaction, now: now) == changes else {
                throw TaskProgress.Problem("A record changed after review. Ask again.")
            }
            try Task.checkCancellation()
            // A single durable save binds the receipt to the actual changes.
            let note = independent ? changes.map(\.line).joined(separator:"\n") : "Approved local changes"
            let receipt = DailyRecord(independent ? "Friday actions" : "Friday approval",note,changes.count)
            receipt.sourceID = run
            transaction.insert(receipt)
            try transaction.save()
            // A failed readback must not be described as a rollback. The write
            // may already have succeeded, so advise checking before retrying.
            let readback = ModelContext(container)
            guard (try? readback.fetchCount(receipts)) == 1,
                  (try? verified(saved:transaction,readback:readback)) == true else {
                return "Saved changes could not all be verified. Check the affected records before repeating the request."
            }
            NotificationCenter.default.post(name:.fridayVerifiedBatch,object:nil)
            if independent { return "Saved \(changes.count) independent changes in Compass.\n" + changes.map(\.line).joined(separator:"\n") }
            return changes.count == 1 ? "Saved. " + changes[0].line : "Saved all \(changes.count) changes in Compass."
        } catch {
            transaction.rollback()
            throw error
        }
    }

    private func verified(saved:ModelContext,readback:ModelContext) throws -> Bool {
        let ids = Set(changes.compactMap(\.id))
        let tasks = try saved.fetch(FetchDescriptor<CompassTask>()).filter { ids.contains($0.id) }
        let stored = try readback.fetch(FetchDescriptor<CompassTask>())
        let rules = try saved.fetch(FetchDescriptor<TaskPlan>()).filter { ids.contains($0.taskID) }
        let plans = try readback.fetch(FetchDescriptor<TaskPlan>())
        for task in tasks {
            guard let copy = stored.first(where:{ $0.id == task.id }), copy.isComplete == task.isComplete,
                  copy.title == task.title, abs(copy.dueDate.timeIntervalSince(task.dueDate)) < 0.001 else { return false }
        }
        for rule in rules {
            guard let copy = plans.first(where:{ $0.taskID == rule.taskID }), copy.priority == rule.priority,
                  copy.goalID == rule.goalID, copy.requirements == rule.requirements else { return false }
        }
        for (index, action) in commands.enumerated() {
            let id = changes[index].id
            switch action {
            case .newGoal, .finishGoal:
                guard let current = try saved.fetch(FetchDescriptor<CompassGoal>()).first(where:{ $0.id == id }),
                      let copy = try readback.fetch(FetchDescriptor<CompassGoal>()).first(where:{ $0.id == id }),
                      current.title == copy.title, current.isComplete == copy.isComplete else { return false }
            case .newHabit, .checkIn:
                guard let current = try saved.fetch(FetchDescriptor<DailyHabit>()).first(where:{ $0.id == id }),
                      let copy = try readback.fetch(FetchDescriptor<DailyHabit>()).first(where:{ $0.id == id }),
                      current.title == copy.title, current.days == copy.days else { return false }
            case .record, .journal, .draft:
                let key = "friday-log:" + insertIDs[index].uuidString
                let query = FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.sourceID == key })
                guard let original = try saved.fetch(query).first, let copy = try readback.fetch(query).first,
                      original.note == copy.note, original.category == copy.category, original.amount == copy.amount else { return false }
            default:
                guard tasks.contains(where:{ $0.id == id }) else { return false }
            }
        }
        return true
    }

    private func stage(in db: ModelContext, now: Date) throws -> [Change] {
        var tasks = try db.fetch(FetchDescriptor<CompassTask>())
        var plans = try db.fetch(FetchDescriptor<TaskPlan>())
        var habits = try db.fetch(FetchDescriptor<DailyHabit>())
        var goals = try db.fetch(FetchDescriptor<CompassGoal>())
        var result: [Change] = []
        var moved = Set<UUID>()
        var promoted = Set<UUID>()
        func matches(_ title: String, _ input: String) -> Bool {
            title.localizedCaseInsensitiveCompare(input) == .orderedSame
        }
        func taskNamed(_ name: String) throws -> CompassTask {
            let candidates = tasks.filter { !$0.isComplete && matches($0.title, name) }
            guard candidates.count == 1, let item = candidates.first else {
                throw TaskProgress.Problem("Use the exact name of one open task for “\(name)”.")
            }
            return item
        }

        func settings(for task: CompassTask) throws -> TaskPlan {
            let existing = plans.filter { $0.taskID == task.id }
            guard existing.count <= 1 else { throw TaskProgress.Problem("Resolve duplicate task settings in Progress first.") }
            if let rule = existing.first { return rule }
            let rule = TaskPlan(taskID:task.id)
            plans.append(rule)
            db.insert(rule)
            return rule
        }

        for (index, action) in commands.enumerated() {
            switch action {
            case .task(let title, let due):
                guard due > now, !tasks.contains(where: {
                    !$0.isComplete && matches($0.title, title) && Calendar.current.isDate($0.dueDate, inSameDayAs: due)
                }) else { throw TaskProgress.Problem("Check the due time and duplicate tasks for “\(title)”.") }
                let task = CompassTask(id: insertIDs[index], title: title, dueDate: due)
                db.insert(task)
                tasks.append(task)
                result.append(Change(line: "Add task \(title) for \(due.formatted()).", id: task.id))
            case .rename(let name,let title):
                let task = try taskNamed(name)
                guard !tasks.contains(where: { !$0.isComplete && $0.id != task.id && matches($0.title,title) }) else {
                    throw TaskProgress.Problem("An open task with the new title already exists.")
                }
                result.append(Change(line:"Rename \(task.title) to \(title).",id:task.id,priorDate:task.dueDate))
                task.title = title
                task.updatedAt = now
            case .newGoal(let title):
                guard !goals.contains(where:{ !$0.isComplete && matches($0.title,title) }) else { throw TaskProgress.Problem("An open goal already has that name.") }
                let goal = CompassGoal(id:insertIDs[index],title:title)
                db.insert(goal)
                goals.append(goal)
                result.append(Change(line:"Create goal \(title).",id:goal.id))
            case .newHabit(let title):
                guard !habits.contains(where:{ matches($0.title,title) }) else { throw TaskProgress.Problem("A habit already has that name.") }
                let habit = DailyHabit(title:title,target:5)
                habit.id = insertIDs[index]
                db.insert(habit)
                habits.append(habit)
                result.append(Change(line:"Create habit \(title) with a five-day weekly target.",id:habit.id))
            case .journal(let text), .draft(let text):
                let draft: Bool
                if case .draft = action { draft = true } else { draft = false }
                let category = draft ? "Draft" : "Journal"
                let record = DailyRecord(category,text,0)
                record.sourceID = "friday-log:" + insertIDs[index].uuidString
                db.insert(record)
                result.append(Change(line:"Save \(category) • \(text)"))
            case .linkGoal(let name,let target):
                let task = try taskNamed(name)
                let candidates = goals.filter { !$0.isComplete && matches($0.title,target) }
                guard candidates.count == 1, let goal = candidates.first else { throw TaskProgress.Problem("Use the exact name of one open goal.") }
                let plan = try settings(for:task)
                guard plan.goalID == nil else { throw TaskProgress.Problem("This task is already linked. Review the current project in Progress.") }
                result.append(Change(line:"Link \(task.title) to goal \(goal.title).",id:task.id,related:goal.id))
                plan.goalID = goal.id
            case .prerequisite(let name,let required):
                let task = try taskNamed(name)
                let prerequisite = try taskNamed(required)
                let plan = try settings(for:task)
                guard task.id != prerequisite.id, !plan.requirements.contains(prerequisite.id),
                      prerequisite.dueDate < task.dueDate else { throw TaskProgress.Problem("Use a different, earlier prerequisite that has not already been linked.") }
                let existing = plan.requirements
                try TaskProgress.validate(task,after:existing + [prerequisite.id],plans:plans,tasks:tasks,requireComplete:false)
                result.append(Change(line:"Require \(prerequisite.title) before \(task.title).",id:task.id,related:prerequisite.id,links:existing))
                if plan.prerequisiteID == nil { plan.prerequisiteID = prerequisite.id }
                else { plan.additionalPrerequisites = (plan.additionalPrerequisites ?? []) + [prerequisite.id] }
            case .record(let label, let amount, let note):
                let money = label == "Income" || label == "Expense"
                let value = money ? (Decimal(amount) / 100).formatted(.currency(code: "USD")) : String(amount)
                let record = DailyRecord(label,note,amount)
                record.sourceID = "friday-log:" + insertIDs[index].uuidString
                db.insert(record)
                result.append(Change(line: "Log \(label) · \(value) \(note) today."))
            case .checkIn(let name):
                let candidates = habits.filter { matches($0.title, name) }
                guard candidates.count == 1, let habit = candidates.first, !habit.days.contains(day) else {
                    throw TaskProgress.Problem("Check that “\(name)” names one habit still open today.")
                }
                habit.days.append(day)
                result.append(Change(line: "Check in for \(habit.title) today.", id: habit.id))
            case .finishGoal(let name):
                let candidates = goals.filter { !$0.isComplete && matches($0.title, name) }
                guard candidates.count == 1, let goal = candidates.first else {
                    throw TaskProgress.Problem("Use the exact name of one open goal for “\(name)”.")
                }
                result.append(Change(line: "Complete goal \(goal.title) without changing its linked tasks.", id: goal.id, priorDate: goal.updatedAt))
                goal.isComplete = true
                goal.updatedAt = now
            case .move(let name, let date):
                let task = try taskNamed(name)
                guard date > now, moved.insert(task.id).inserted else {
                    throw TaskProgress.Problem("Move an existing task once, to a future time.")
                }
                result.append(Change(line: "Move \(task.title) from \(task.dueDate.formatted()) to \(date.formatted()).", id: task.id, priorDate: task.dueDate))
                task.dueDate = date
                task.updatedAt = now
            case .prioritize(let name), .setPriority(let name,_):
                let task = try taskNamed(name)
                let level: Int
                if case .setPriority(_,let value) = action { level = value } else { level = 2 }
                guard (0...2).contains(level), promoted.insert(task.id).inserted else { throw TaskProgress.Problem("Choose only one priority per task.") }
                let plan = try settings(for:task)
                guard plan.priority != level else { throw TaskProgress.Problem("“\(name)” already has that priority.") }
                let label = ["low","normal","high"][level]
                result.append(Change(line:"Make \(task.title) \(label) priority.",id:task.id,priorDate:task.dueDate,priorPriority:plan.priority))
                plan.priority = level
            case .finish(let name):
                let task = try taskNamed(name)
                let settings = plans.filter { $0.taskID == task.id }
                guard !insertIDs.contains(task.id), !moved.contains(task.id), !promoted.contains(task.id),
                      settings.count <= 1, (settings.first?.repeatDays ?? 0) == 0 else {
                    throw TaskProgress.Problem("Complete repeating or newly edited tasks separately.")
                }
                try TaskProgress.validate(task, after: settings.first?.requirements ?? [], plans: plans, tasks: tasks, requireComplete: true)
                result.append(Change(line: "Complete task \(task.title) due \(task.dueDate.formatted()).", id: task.id, priorDate: task.updatedAt))
                task.isComplete = true
                task.updatedAt = now
            case .event, .reminder, .clarify:
                throw TaskProgress.Problem("Run calendar or reminder requests separately.")
            }
        }
        for plan in plans where moved.contains(plan.taskID) || !moved.isDisjoint(with:plan.requirements) {
            guard let item = tasks.first(where:{ $0.id == plan.taskID && !$0.isComplete }) else { continue }
            if tasks.contains(where:{ plan.requirements.contains($0.id) && !$0.isComplete && $0.dueDate >= item.dueDate }) {
                throw TaskProgress.Problem("The new times conflict with prerequisites. Adjust both deadlines together.")
            }
        }
        return result
    }
}

extension Notification.Name { static let fridayVerifiedBatch = Notification.Name("compass.verifiedBatch") }
