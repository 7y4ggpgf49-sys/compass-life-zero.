import SwiftUI
import SwiftData
import UIKit
import Combine

// Sidecar records keep the existing task, goal and encrypted backup formats readable.
@Model final class TaskPlan {
    var taskID: UUID
    var goalID: UUID?
    var prerequisiteID: UUID?
    var additionalPrerequisites: [UUID]?
    var requirements: [UUID] {
        [prerequisiteID].compactMap { $0 } + (additionalPrerequisites ?? [])
    }
    var priority: Int
    var repeatDays: Int
    var nextID: UUID?

    init(taskID: UUID, goal: UUID? = nil, priority: Int = 1, repeatDays: Int = 0) {
        self.taskID = taskID
        self.goalID = goal
        self.priority = priority
        self.repeatDays = repeatDays
    }
}

@Model final class DailyHabit {
    var id: UUID
    var title: String
    var area: String = "Discipline"
    var days: [String]
    var target: Int

    init(title: String, target: Int) {
        id = UUID()
        self.title = title
        days = []
        self.target = target
    }

    // A check-in belongs to the local civil date even after changing time zones.
    static func key(_ date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return "\(parts.year ?? 0)-\(parts.month ?? 0)-\(parts.day ?? 0)"
    }

    func streak(asOf date: Date) -> Int {
        let days = Set(self.days)
        var cursor = date
        var count = 0
        while days.contains(Self.key(cursor)) {
            count += 1
            guard let prior = Calendar.current.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = prior
        }
        return count
    }
}

@MainActor enum TaskProgress {
    struct Problem: LocalizedError {
        let errorDescription: String?
        init(_ message: String) { errorDescription = message }
    }

    static func validate(_ task: CompassTask, after prerequisites: [UUID], plans: [TaskPlan],
                         tasks: [CompassTask], requireComplete: Bool) throws {
        var links = Dictionary(plans.map { ($0.taskID,$0.requirements) },uniquingKeysWith:{ first,_ in first })
        links[task.id] = prerequisites
        let byID = Dictionary(tasks.map { ($0.id,$0) },uniquingKeysWith:{ first,_ in first })
        for id in try TaskDependencies.ancestors(of:task.id,links:links) {
            guard let item = byID[id] else {
                throw Problem("A prerequisite is missing. Change the link in Progress.")
            }
            if requireComplete && !item.isComplete { throw Problem("Finish “\(item.title)” first.") }
        }
    }

    static func nextDue(from due: Date, every days: Int, now: Date, calendar: Calendar = .current) throws -> Date {
        if days == TaskCadence.monthly, let date = TaskCadence.nextMonth(from:due,after:now,calendar:calendar) { return date }
        guard days > 0 else { throw Problem("Use a positive repeat interval.") }
        let gap = calendar.dateComponents([.day], from: calendar.startOfDay(for: due),
                                          to: calendar.startOfDay(for: now)).day ?? 0
        let offset = max(1, gap / days) * days
        guard let candidate = calendar.date(byAdding: .day, value: offset, to: due) else {
            throw Problem("Could not calculate the next due date.")
        }
        if candidate > now { return candidate }
        guard let future = calendar.date(byAdding: .day, value: offset + days, to: due) else {
            throw Problem("Could not calculate the next due date.")
        }
        return future
    }

    static func toggle(_ task: CompassTask, context: ModelContext) throws {
        let plans = try context.fetch(FetchDescriptor<TaskPlan>())
        let now = Date()
        if !task.isComplete, let plan = plans.first(where: { $0.taskID == task.id }) {
            if !plan.requirements.isEmpty {
                try validate(task, after: plan.requirements, plans: plans,
                             tasks: try context.fetch(FetchDescriptor<CompassTask>()), requireComplete: true)
            }
            // Keep an existing successor when reopening and completing the same occurrence.
            if plan.repeatDays != 0 && plan.nextID == nil {
                let due = try nextDue(from: task.dueDate, every: plan.repeatDays, now: now)
                let successor = CompassTask(title: task.title, dueDate: due)
                let next = TaskPlan(taskID: successor.id, goal: plan.goalID, priority: plan.priority, repeatDays: plan.repeatDays)
                next.prerequisiteID = plan.prerequisiteID
                next.additionalPrerequisites = plan.additionalPrerequisites
                context.insert(successor)
                context.insert(next)
                plan.nextID = successor.id
            }
        }
        task.isComplete.toggle()
        task.updatedAt = now
        do { try context.save() }
        catch { context.rollback(); throw error }
    }
}

struct ProgressDesk: View {
    @Environment(\.modelContext) private var db
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Query(sort: \CompassGoal.createdAt) private var goals: [CompassGoal]
    @Query private var plans: [TaskPlan]
    @Query(sort: \DailyHabit.title) private var habits: [DailyHabit]
    @State private var habitName = ""
    @State private var target = 5
    @State private var area = "Discipline"
    @State private var notice = ""
    @State private var recover = false
    @State private var deleting: DailyHabit?
    @State private var now = Date()

    private func plan(_ task: CompassTask) -> TaskPlan? { plans.first { $0.taskID == task.id } }
    private var overdue: [CompassTask] { tasks.filter { !$0.isComplete && $0.dueDate < now } }
    private var ranked: [CompassTask] {
        let priorities = Dictionary(plans.map { ($0.taskID, $0.priority) }, uniquingKeysWith: { first, _ in first })
        return tasks.filter { !$0.isComplete }.sorted {
            let a = priorities[$0.id] ?? 1
            let b = priorities[$1.id] ?? 1
            return a == b ? $0.dueDate < $1.dueDate : a > b
        }
    }

    var body: some View {
        CompassList {
            if !notice.isEmpty { Text(notice).foregroundStyle(.red) }
            NavigationLink("Skill tree and achievements") { GrowthDesk() }
            NavigationLink("Goals and checkpoints") { GoalDesk() }
            NavigationLink("Project milestones and shoots") { ProjectDesk() }
            review
            habitList
            Section("Task priority and scheduling") {
                if ranked.isEmpty { Text("Add a task in Planner to set its priority, recurrence or prerequisite.") }
                ForEach(ranked) { task in
                    NavigationLink {
                        TaskPlanEditor(task: task, plan: plan(task))
                    } label: {
                        VStack(alignment: .leading) {
                            Text(task.title)
                            Text(task.dueDate.formatted()).font(.caption).fridayLens(.deadline)
                            if let entry = plan(task) {
                                if entry.priority == 2 { Text("High priority").foregroundStyle(.yellow) }
                                if entry.repeatDays == TaskCadence.monthly { Text("Monthly").font(.caption) }
                                else if entry.repeatDays > 0 { Text("Repeats every \(entry.repeatDays) days").font(.caption) }
                                if let required = tasks.first(where: { entry.requirements.contains($0.id) && !$0.isComplete }) {
                                    Text("Waiting for " + required.title).font(.caption).fridayLens()
                                }
                            }
                        }
                    }
                }
            }
            Text("Habits and task settings stay on this device. Task and goal records use the existing backup system.").font(.footnote)
        }
        .pageIdentity("ProgressDesk").navigationTitle("Progress")
        .onAppear { now = Date() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in now = Date() }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in now = Date() }
        .confirmationDialog("Move overdue tasks to tomorrow at their current local times?", isPresented: $recover) {
            Button("Move \(overdue.count) tasks") { reschedule() }
        }
        .alert("Delete habit and check-ins?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }), presenting: deleting) { habit in
            Button("Delete", role: .destructive) { db.delete(habit); save() }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var review: some View {
        Section("Weekly review") {
            let week = Calendar.current.date(byAdding: .day, value: -7, to: now) ?? now
            LabeledContent("Completed tasks updated in 7 days", value: tasks.filter { $0.isComplete && $0.updatedAt >= week }.count.formatted())
            LabeledContent("Completed goals", value: "\(goals.filter(\.isComplete).count) of \(goals.count)")
            ForEach(goals) { goal in
                let ids = Set(plans.filter { $0.goalID == goal.id }.map(\.taskID))
                let linked = tasks.filter { ids.contains($0.id) }
                let done = linked.filter(\.isComplete).count
                if !linked.isEmpty {
                    ProgressView(value: Double(done), total: Double(linked.count)) {
                        Text("\(goal.title) · \(done)/\(linked.count)")
                    }
                }
            }
            Button("Recover \(overdue.count) overdue tasks") { recover = true }.disabled(overdue.isEmpty)
        }
    }

    private var habitList: some View {
        Section("Habits • last seven days") {
            LifeFill(field:"habit",target:$habitName)
            TextField("New habit", text: $habitName).guideField("New habit",empty:habitName.isEmpty)
            Picker("Skill", selection: $area) {
                ForEach(GrowthDesk.areas, id: \.self) { Text($0) }
            }
            Stepper("Target \(target) days per week", value: $target, in: 1...7)
            Button("Add habit") {
                let title = habitName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !title.isEmpty else { return }
                guard !habits.contains(where: { $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame }) else {
                    notice = "That habit already exists."; return
                }
                let newHabit = DailyHabit(title: title, target: target)
                newHabit.area = area
                db.insert(newHabit)
                save()
                if notice.isEmpty { habitName = "" }
            }
            ForEach(habits) { habit in
                let key = DailyHabit.key(now)
                let checked = habit.days.contains(key)
                let week = (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: -$0, to: now) }.map(DailyHabit.key)
                let count = Set(habit.days).intersection(week).count
                Button {
                    let today = DailyHabit.key(Date())
                    if habit.days.contains(today) { habit.days.removeAll { $0 == today } }
                    else { habit.days.append(today) }
                    save()
                } label: {
                    VStack(alignment: .leading) {
                        Label(habit.title, systemImage: checked ? "checkmark.circle.fill" : "circle")
                        Text("\(count)/\(habit.target) this week · \(habit.streak(asOf: now)) consecutive days through today")
                            .font(.caption)
                    }
                }
                .accessibilityValue(checked ? "Checked in today" : "Due today")
                .contextMenu {
                    ForEach(GrowthDesk.areas, id: \.self) { branch in
                        Button(branch) { habit.area = branch; save() }
                    }
                }
                .swipeActions { Button("Delete", role: .destructive) { deleting = habit } }
            }
        }
    }

    private func reschedule() {
        let calendar = Calendar.current
        let items = overdue
        guard let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: Date())) else {
            notice = "Could not calculate tomorrow."; return
        }
        let dates = items.compactMap { item in
            calendar.nextDate(after: tomorrow.addingTimeInterval(-1),
                              matching: calendar.dateComponents([.hour, .minute], from: item.dueDate),
                              matchingPolicy: .nextTime)
        }
        guard dates.count == items.count else { notice = "Could not move tasks. Try again."; return }
        for (item, due) in zip(items, dates) {
            item.dueDate = due
            item.updatedAt = Date()
        }
        save()
    }

    private func save() {
        do { try db.save(); notice = ""; now = Date() }
        catch { db.rollback(); notice = error.localizedDescription }
    }
}

struct TaskPlanEditor: View {
    let task: CompassTask
    let plan: TaskPlan?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \CompassGoal.title) private var goals: [CompassGoal]
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Query private var plans: [TaskPlan]
    @State private var goal: UUID?
    @State private var prerequisites: [UUID] = []
    @State private var priority = 1
    @State private var interval = 0
    @State private var message = ""

    var body: some View {
        CompassForm {
                if !prerequisites.isEmpty {
                    let dependencies = tasks.filter { prerequisites.contains($0.id) }
                    let done = dependencies.filter(\.isComplete).count
                    VStack(alignment:.leading) {
                        ProgressView(value:Double(done),total:Double(prerequisites.count)) {
                            Text("\(done) of \(prerequisites.count) prerequisites finished")
                        }
                        ForEach(dependencies.filter { !$0.isComplete }) { dependency in
                            Label(dependency.title,systemImage:"arrow.turn.down.right")
                        }
                    }.padding().compassCard()
                }
            Section(task.title) {
                Picker("Goal", selection: $goal) {
                    Text("None").tag(nil as UUID?)
                    ForEach(goals) { item in Text(item.title).tag(Optional(item.id)) }
                }
                DisclosureGroup("Finish first · \(prerequisites.count)") {
                    Button("Clear all") { prerequisites = [] }.disabled(prerequisites.isEmpty)
                    ForEach(tasks.filter { $0.id != task.id }) { item in
                        Toggle(item.title + " · " + item.dueDate.formatted(), isOn: Binding(
                            get: { prerequisites.contains(item.id) },
                            set: { selected in
                                prerequisites.removeAll { $0 == item.id }
                                if selected { prerequisites.append(item.id) }
                            }))
                    }
                }
                Picker("Priority", selection: $priority) {
                    Text("Low").tag(0)
                    Text("Normal").tag(1)
                    Text("High").tag(2)
                }
                Picker("Repeat", selection: $interval) {
                    Text("Never").tag(0)
                    Text("Daily").tag(1)
                    Text("Weekly").tag(7)
                    Text("Every two weeks").tag(14)
                    Text("Monthly").tag(TaskCadence.monthly)
                    Text("Custom").tag([0,1,7,14,-1].contains(interval) ? 2 : interval)
                }.disabled(plan?.nextID != nil)
                if interval > 0 && plan?.nextID == nil {
                    Stepper("Every \(interval) days",value:$interval,in:1...366)
                }
                Text("Completing a recurring task schedules the next future occurrence. Missed occurrences are skipped. Reopening a task keeps its existing successor.")
                    .font(.caption)
            }
            if !message.isEmpty { Text(message).foregroundStyle(.red) }
            Button("Save task settings") {
                do {
                    try TaskProgress.validate(task, after: prerequisites, plans: plans, tasks: tasks, requireComplete: false)
                    let entry = plan ?? TaskPlan(taskID: task.id)
                    if plan == nil { context.insert(entry) }
                    entry.goalID = goal
                    entry.prerequisiteID = prerequisites.first
                    entry.additionalPrerequisites = Array(prerequisites.dropFirst())
                    entry.priority = priority
                    entry.repeatDays = interval
                    do { try context.save() } catch { context.rollback(); throw error }
                    dismiss()
                } catch { message = error.localizedDescription }
            }
        }
        .pageIdentity("TaskPlanEditor").navigationTitle("Task settings")
        .onAppear {
            goal = plan?.goalID
            prerequisites = plan?.requirements ?? []
            priority = plan?.priority ?? 1
            interval = plan?.repeatDays ?? 0
        }
    }
}
