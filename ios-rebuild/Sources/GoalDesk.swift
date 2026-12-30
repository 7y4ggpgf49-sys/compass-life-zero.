import SwiftUI
import SwiftData
import Charts

@Model final class GoalMetric {
    var goalID: UUID
    var target: Int
    var achieved: Int
    var unit: String
    var deadline: Date

    init(goalID: UUID, target: Int, achieved: Int, unit: String, deadline: Date) {
        self.goalID = goalID
        self.target = target
        self.achieved = achieved
        self.unit = unit
        self.deadline = deadline
    }
}

struct GoalDesk: View {
    @Query(sort: \CompassGoal.createdAt, order: .reverse) private var goals: [CompassGoal]
    @Query private var metrics: [GoalMetric]
    @Environment(\.modelContext) private var db
    @State private var name = ""
    @State private var error = ""

    var body: some View {
        CompassList {
            Section {
                let count = goals.filter(\.isComplete).count
                Text("\(count) of \(goals.count) complete").font(.title.bold()).foregroundStyle(Atlas.metal).fridayLens()
                ProgressView(value: Double(count), total: Double(max(1,goals.count)))
                LifeFill(field:"goal",target:$name)
                TextField("New goal", text: $name).guideField("New goal",empty:name.isEmpty)
                Button("Create goal") {
                    db.insert(CompassGoal(title: name.trimmingCharacters(in: .whitespacesAndNewlines)))
                    do { try db.save(); name = ""; error = "" }
                    catch { db.rollback(); self.error = error.localizedDescription }
                }.disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }.listRowBackground(CompassPane().fridayLens())
            Section("Track a goal") {
                ForEach(goals) { goal in
                    let metric = metrics.first { $0.goalID == goal.id }
                    NavigationLink {
                        GoalEditor(goal: goal, metric: metric)
                    } label: {
                        VStack(alignment: .leading, spacing: 6) {
                            Label(goal.title, systemImage: goal.isComplete ? "checkmark.seal.fill" : "target").fridayLens()
                            if let metric {
                                ProgressView(value: Double(min(metric.achieved,metric.target)), total: Double(metric.target))
                                Text("\(metric.achieved)/\(metric.target) \(metric.unit) · " + metric.deadline.formatted(date: .abbreviated, time: .omitted)).font(.caption).fridayLens(.deadline)
                            }
                        }.padding(.vertical, 6)
                    }
                }
            }
        }.pageIdentity("GoalDesk").navigationTitle("Goals").tint(Atlas.accent)
    }
}

private struct GoalEditor: View {
    let goal: CompassGoal
    let metric: GoalMetric?
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Query private var plans: [TaskPlan]
    @Environment(\.modelContext) private var db
    @Environment(\.dismiss) private var dismiss
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Goal progress" },sort:\DailyRecord.created) private var history:[DailyRecord]
    @State private var initialized = false
    @State private var target = ""
    @State private var achieved = "0"
    @State private var unit = ""
    @State private var deadline = Calendar.current.date(byAdding: .day, value: 28, to: Date()) ?? Date()
    @State private var count = 4
    @State private var detail = ""
    @State private var completed = false
    @State private var error = ""

    private struct Step: Identifiable {
        let id: Int
        let title: String
        let due: Date
    }

    private var draft: [Step] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let days = calendar.dateComponents([.day], from: today, to: calendar.startOfDay(for: deadline)).day ?? 0
        guard let goalValue = Int(target), let current = Int(achieved), current >= 0, goalValue > current,
              goalValue <= 1_000_000_000, (1...365).contains(days), !completed, !unit.isEmpty else { return [] }
        let n = min(days, count, goalValue - current)
        return (1...n).compactMap { i in
            let offset = (days * i + n - 1) / n
            guard let due = calendar.date(byAdding: .day, value: offset - days, to: deadline) else { return nil }
            let checkpoint = current + ((goalValue - current) * i + n - 1) / n
            return Step(id: i, title: "\(goal.title) · \(checkpoint)/\(goalValue) \(unit)", due: due)
        }
    }

    var body: some View {
        CompassForm("GoalEditor",["Checkpoint preview", "Linked tasks"]) {
            Section {
                VStack(alignment:.leading,spacing:12) {
                    Text(goal.title).font(.title2.bold())
                    if let total = Double(target),let progress = Double(achieved),total > 0,progress >= 0,total.isFinite,progress.isFinite {
                        ProgressView(value:min(total,progress),total:total)
                        Text("\(achieved) of \(target) \(unit)").monospacedDigit()
                    }
                    Label(deadline.formatted(date:.abbreviated,time:.shortened),systemImage:"flag.checkered")
                }.padding().compassCard().fridayLens(.deadline)
            }
            Section("Measurement") {
                if let total = Int(target),total > 0,let value = Int(achieved),value >= 0 {
                    ProgressView(value:min(1,Double(value)/Double(total))) {
                        Text((Double(value)/Double(total)).formatted(.percent.precision(.fractionLength(0...1)))+" of target")
                    }
                }
                let changes = history.filter { $0.sourceID == "goal-progress:"+goal.id.uuidString }
                if !changes.isEmpty {
                    Chart(changes) { row in
                        LineMark(x:.value("Date",row.created),y:.value("Percent",Double(row.amount)/100)).symbol(.circle)
                    }.frame(height:145)
                    Text("Percentage at each saved update").font(.caption)
                }
                TextField("Details", text: $detail, axis: .vertical)
                TextField("Target units", text: $target).guideField("Target units",empty:target.isEmpty).keyboardType(.numberPad)
                TextField("Completed units", text: $achieved).guideField("Completed units",empty:achieved.isEmpty).keyboardType(.numberPad)
                TextField("Unit, e.g. chapters", text: $unit).guideField("Unit, e.g. chapters",empty:unit.isEmpty)
                DatePicker("Deadline", selection: $deadline)
                Toggle("Goal complete", isOn: $completed)
                Button("Save progress only") { save([]) }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }
            Section("Checkpoint preview") {
                Stepper("Up to \(count) checkpoints", value: $count, in: 1...8)
                let steps = draft
                if steps.isEmpty {
                    Text("Use a positive whole-number target, a lower completed amount and a deadline in the next 365 days for an open goal.").font(.caption)
                }
                ForEach(steps) { step in
                    Text(step.title + "\n" + step.due.formatted()).font(.callout).fridayLens(.deadline)
                }
                Button("Save and add missing checkpoints to Tasks") { save(steps) }.disabled(steps.isEmpty)
                Text("Existing tasks stay in place. Completing tasks does not change your measured progress.").font(.caption)
            }.id("Checkpoint preview")
            Section("Linked tasks") {
                let ids = Set(plans.filter { $0.goalID == goal.id }.map(\.taskID))
                ForEach(tasks.filter { ids.contains($0.id) }) { task in
                    Label(task.title, systemImage: task.isComplete ? "checkmark.circle" : "circle")
                }
            }.id("Linked tasks")
        }.pageIdentity("GoalEditor").navigationTitle("Goal details").tint(Atlas.accent)
        .onAppear {
            guard !initialized else { return }; initialized = true
            detail = goal.detail
            completed = goal.isComplete
            if let metric {
                target = String(metric.target)
                achieved = String(metric.achieved)
                unit = metric.unit
                deadline = metric.deadline
            }
        }
    }

    private func save(_ steps: [Step]) {
        if metric != nil || !target.isEmpty || !unit.isEmpty || achieved != "0" {
            guard let value = Int(target), (1...1_000_000_000).contains(value),
                  let actual = Int(achieved), (0...1_000_000_000).contains(actual),
                  !unit.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                error = "Enter a positive integer target, nonnegative progress and a unit."
                return
            }
            if metric?.target != value || metric?.achieved != actual {
                let row = DailyRecord("Goal progress",goal.title,Int((Double(actual)*10000/Double(value)).rounded()))
                row.sourceID = "goal-progress:"+goal.id.uuidString
                db.insert(row)
            }
            if let metric {
                metric.target = value
                metric.achieved = actual
                metric.deadline = deadline
                metric.unit = unit
            } else {
                db.insert(GoalMetric(goalID: goal.id, target: value, achieved: actual, unit: unit, deadline: deadline))
            }
        }
        goal.detail = detail
        goal.isComplete = completed
        goal.updatedAt = Date()
        let linked = Set(plans.filter { $0.goalID == goal.id }.map(\.taskID))
        for step in steps {
            if tasks.contains(where: { linked.contains($0.id) && $0.title == step.title }) { continue }
            let task = CompassTask(title: step.title, dueDate: step.due)
            db.insert(task)
            db.insert(TaskPlan(taskID: task.id, goal: goal.id))
        }
        do { try db.save(); dismiss() } catch { db.rollback(); self.error = error.localizedDescription }
    }
}
