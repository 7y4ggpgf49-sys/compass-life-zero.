import Foundation
import SwiftData

// Optional addition to the authenticated v1 recovery file. Older copies have
// no extras and older readers can continue to read the core records.
struct RecoveryExtras: Codable {
    struct Bill: Codable {
        let id, title: String
        let cents: Int
        let due: Date
        let frequency: String
        let anchor: Int
        let category: String
        let paid: Bool
        let paidDate: Date?
        let actualPaid: Int?
    }

    struct Habit: Codable {
        let id: UUID
        let title: String
        var area: String?
        let days: [String]
        let target: Int
    }

    struct Plan: Codable {
        let taskID: UUID
        let goalID, prerequisiteID, nextID: UUID?
        let additionalPrerequisites: [UUID]?
        let priority, repeatDays: Int
    }

    struct Routine: Codable {
        let id: UUID
        let title: String
        let steps: [String]
        let next: Date
        let interval: Int
        var paused: Bool
        let manualOnly: Bool?
        let history: [Date]
        let requiredTaskID: UUID?
        let requiredLogCategory: String?
        let policyData: Data?
    }

    struct Metric: Codable {
        let goalID: UUID
        let target, achieved: Int
        let unit: String
        let deadline: Date
    }

    struct Card: Codable {
        let question, answer: String
        let due: Date
        let stage, attempts, remembered: Int
    }

    struct Project: Codable {
        let title: String
        let shoot: Bool
        let scheduled: Date
        let steps, done: [String]
        let quarters, rate, costs, markup: Int
    }

    let metrics: [Metric]?
    let cards: [Card]?
    let projects: [Project]?
    let bills: [Bill]
    let habits: [Habit]
    let plans: [Plan]
    let routines: [Routine]

    init(_ db: ModelContext) throws {
        metrics = try db.fetch(FetchDescriptor<GoalMetric>()).map {
            Metric(goalID: $0.goalID, target: $0.target, achieved: $0.achieved, unit: $0.unit, deadline: $0.deadline)
        }
        cards = try db.fetch(FetchDescriptor<LearningCard>()).map {
            Card(question: $0.question, answer: $0.answer, due: $0.due, stage: $0.stage,
                 attempts: $0.attempts, remembered: $0.remembered)
        }
        projects = try db.fetch(FetchDescriptor<CompassProject>()).map {
            Project(title: $0.title, shoot: $0.shoot, scheduled: $0.scheduled,
                    steps: $0.steps, done: $0.done, quarters: $0.quarters, rate: $0.rate, costs: $0.costs, markup: $0.markup)
        }
        bills = try db.fetch(FetchDescriptor<CompassBill>()).map {
            Bill(id: $0.id, title: $0.title, cents: $0.cents, due: $0.due, frequency: $0.frequency,
                 anchor: $0.anchor, category: $0.category, paid: $0.paid, paidDate: $0.paidDate, actualPaid: $0.actualPaid)
        }
        habits = try db.fetch(FetchDescriptor<DailyHabit>()).map {
            Habit(id: $0.id, title: $0.title, area: $0.area, days: $0.days, target: $0.target)
        }
        plans = try db.fetch(FetchDescriptor<TaskPlan>()).map {
            Plan(taskID: $0.taskID, goalID: $0.goalID, prerequisiteID: $0.prerequisiteID,
                 nextID: $0.nextID, additionalPrerequisites: $0.additionalPrerequisites, priority: $0.priority, repeatDays: $0.repeatDays)
        }
        routines = try db.fetch(FetchDescriptor<CompassRoutine>()).map {
            Routine(id: $0.id, title: $0.title, steps: $0.steps, next: $0.next, interval: $0.interval,
                    paused: $0.paused, manualOnly: $0.manualOnly, history: $0.history,
                    requiredTaskID: $0.requiredTaskID, requiredLogCategory: $0.requiredLogCategory, policyData: $0.policyData)
        }
    }

    func validate() throws {
        for row in routines { _ = try RoutinePolicy.read(row.policyData) }
        guard (metrics ?? []).allSatisfy({ (1...1_000_000_000).contains($0.target)
                && (0...1_000_000_000).contains($0.achieved) }),
              (cards ?? []).allSatisfy({ (0...4).contains($0.stage) && (0...1_000_000_000).contains($0.attempts)
                && $0.remembered >= 0 && $0.remembered <= $0.attempts }),
              (projects ?? []).allSatisfy({ (0...960).contains($0.quarters) && (0...100).contains($0.markup)
                && (0...10_000_000_000).contains($0.rate) && (0...10_000_000_000).contains($0.costs) }),
              bills.allSatisfy({ !$0.id.isEmpty && (0...1_000_000_000).contains($0.cents)
                && (0...1_000_000_000).contains($0.actualPaid ?? 0) && (1...31).contains($0.anchor) }),
              habits.allSatisfy({ (1...7).contains($0.target) }),
              plans.allSatisfy({ (0...2).contains($0.priority) && (-1...366).contains($0.repeatDays) }),
              routines.allSatisfy({ (0...366).contains($0.interval) && (1...12).contains($0.steps.count) })
        else { throw CocoaError(.fileReadCorruptFile) }
    }

    func insertMissing(in db: ModelContext, tasks: Set<UUID>, goals: Set<UUID>, resume: Bool) throws -> Int {
        var billIDs = Set(try db.fetch(FetchDescriptor<CompassBill>()).map(\.id))
        var habitIDs = Set(try db.fetch(FetchDescriptor<DailyHabit>()).map(\.id))
        var routineIDs = Set(try db.fetch(FetchDescriptor<CompassRoutine>()).map(\.id))
        let existing = try db.fetch(FetchDescriptor<TaskPlan>())
        var planIDs = Set(existing.map(\.taskID))
        var links = [UUID:[UUID]]()
        for plan in existing { links[plan.taskID] = plan.requirements }
        var inserted = 0
        var metricIDs = Set(try db.fetch(FetchDescriptor<GoalMetric>()).map(\.goalID))
        for metric in metrics ?? [] where goals.contains(metric.goalID) && metricIDs.insert(metric.goalID).inserted {
            db.insert(GoalMetric(goalID: metric.goalID, target: metric.target, achieved: metric.achieved,
                                 unit: metric.unit, deadline: metric.deadline))
            inserted += 1
        }
        // These two models lack portable UUIDs. Consume one existing match per
        // incoming row so distinct copies in a fresh backup are retained.
        var cardMatches = Dictionary(grouping: try db.fetch(FetchDescriptor<LearningCard>()),
                                     by: { [$0.question, $0.answer] }).mapValues { $0.count }
        for card in cards ?? [] {
            let key = [card.question, card.answer]
            if cardMatches[key, default: 0] > 0 { cardMatches[key, default: 0] -= 1; continue }
            let item = LearningCard(question: card.question, answer: card.answer)
            item.due = card.due
            item.stage = card.stage
            item.attempts = card.attempts
            item.remembered = card.remembered
            db.insert(item)
            inserted += 1
        }
        struct ProjectKey: Hashable {
            let title: String
            let scheduled: Date
            let shoot: Bool
        }
        var projectMatches = Dictionary(grouping: try db.fetch(FetchDescriptor<CompassProject>()),
                                     by: { ProjectKey(title: $0.title, scheduled: $0.scheduled, shoot: $0.shoot) }).mapValues { $0.count }
        for project in projects ?? [] {
            let key = ProjectKey(title: project.title, scheduled: project.scheduled, shoot: project.shoot)
            if projectMatches[key, default: 0] > 0 { projectMatches[key, default: 0] -= 1; continue }
            let item = CompassProject(title: project.title, shoot: project.shoot, scheduled: project.scheduled)
            item.steps = project.steps
            item.done = project.done
            item.quarters = project.quarters
            item.rate = project.rate
            item.costs = project.costs
            item.markup = project.markup
            db.insert(item)
            inserted += 1
        }
        for bill in bills where billIDs.insert(bill.id).inserted {
            db.insert(CompassBill(id: bill.id, title: bill.title, cents: bill.cents, due: bill.due,
                                  frequency: bill.frequency, anchor: bill.anchor, category: bill.category,
                                  paid: bill.paid, paidDate: bill.paidDate, actualPaid: bill.actualPaid))
            inserted += 1
        }
        for habit in habits where habitIDs.insert(habit.id).inserted {
            let item = DailyHabit(title: habit.title, target: habit.target)
            item.id = habit.id
            if let area = habit.area { item.area = area }
            item.days = habit.days
            db.insert(item)
            inserted += 1
        }
        for routine in routines where routineIDs.insert(routine.id).inserted {
            let item = CompassRoutine(title: routine.title, steps: routine.steps, next: routine.next, interval: routine.interval)
            item.id = routine.id
            item.history = routine.history
            item.paused = !resume || routine.paused
            item.manualOnly = routine.manualOnly
            // Preserve unresolved IDs so missing tasks cannot silently enable a run.
            item.requiredTaskID = routine.requiredTaskID
            item.requiredLogCategory = routine.requiredLogCategory
            item.policyData = routine.policyData
            db.insert(item)
            inserted += 1
        }
        for plan in plans where tasks.contains(plan.taskID) && planIDs.insert(plan.taskID).inserted {
            let item = TaskPlan(taskID: plan.taskID, goal: plan.goalID, priority: plan.priority, repeatDays: plan.repeatDays)
            // Losing a successor ID can generate the same recurrence twice.
            // A missing prerequisite must still block completion until repaired.
            item.nextID = plan.nextID
            item.prerequisiteID = plan.prerequisiteID
            item.additionalPrerequisites = plan.additionalPrerequisites
            links[item.taskID] = item.requirements
            _ = try TaskDependencies.ancestors(of:item.taskID,links:links)
            db.insert(item)
            inserted += 1
        }
        return inserted
    }
}
