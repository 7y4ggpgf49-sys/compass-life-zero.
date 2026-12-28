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
    }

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

    func apply(in container: ModelContainer) throws -> String {
        let now = Date()
        guard expires > now, DailyHabit.key(now) == day else { throw TaskProgress.Problem("This proposal expired. Ask again.") }
        let transaction = ModelContext(container)
        transaction.autosaveEnabled = false
        do {
            guard try stage(in: transaction, now: now) == changes else {
                throw TaskProgress.Problem("A record changed after review. Ask again.")
            }
            try Task.checkCancellation()
            try transaction.save()
            return changes.count == 1 ? "Saved. " + changes[0].line : "Saved all \(changes.count) changes in Compass."
        } catch {
            transaction.rollback()
            throw error
        }
    }

    private func stage(in db: ModelContext, now: Date) throws -> [Change] {
        var tasks = try db.fetch(FetchDescriptor<CompassTask>())
        var plans = try db.fetch(FetchDescriptor<TaskPlan>())
        let habits = try db.fetch(FetchDescriptor<DailyHabit>())
        let goals = try db.fetch(FetchDescriptor<CompassGoal>())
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
            case .record(let label, let amount, let note):
                let money = label == "Income" || label == "Expense"
                let value = money ? (Decimal(amount) / 100).formatted(.currency(code: "USD")) : String(amount)
                db.insert(DailyRecord(label, note, amount))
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
                guard date > now, !insertIDs.contains(task.id), moved.insert(task.id).inserted else {
                    throw TaskProgress.Problem("Move an existing task once, to a future time.")
                }
                result.append(Change(line: "Move \(task.title) from \(task.dueDate.formatted()) to \(date.formatted()).", id: task.id, priorDate: task.dueDate))
                task.dueDate = date
                task.updatedAt = now
            case .prioritize(let name):
                let task = try taskNamed(name)
                let settings = plans.filter { $0.taskID == task.id }
                guard settings.count <= 1, promoted.insert(task.id).inserted else {
                    throw TaskProgress.Problem("Check duplicate priority settings for “\(name)”.")
                }
                let plan = settings.first ?? TaskPlan(taskID: task.id)
                guard plan.priority != 2 else { throw TaskProgress.Problem("“\(name)” already has high priority.") }
                result.append(Change(line: "Make \(task.title) high priority.", id: task.id, priorDate: task.dueDate, priorPriority: plan.priority))
                if settings.isEmpty { db.insert(plan); plans.append(plan) }
                plan.priority = 2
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
        return result
    }
}
