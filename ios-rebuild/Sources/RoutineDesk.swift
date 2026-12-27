import SwiftData
import SwiftUI

@Model final class CompassRoutine {
    var id: UUID
    var title: String
    var steps: [String]
    var next: Date
    var interval: Int
    var paused: Bool
    var history: [Date]
    var requiredTaskID: UUID?
    var requiredLogCategory: String?

    func canRun(completed: Set<UUID>, categories: Set<String>) -> Bool {
        if let id = requiredTaskID, !completed.contains(id) { return false }
        if let kind = requiredLogCategory, !categories.contains(kind) { return false }
        return true
    }

    init(title: String, steps: [String], next: Date, interval: Int) {
        id = UUID()
        self.title = title
        self.steps = steps
        self.next = next
        self.interval = interval
        paused = false
        history = []
    }

    @MainActor static func process(_ container: ModelContainer, now: Date = .now) throws {
        let db = ModelContext(container)
        db.autosaveEnabled = false
        let due = try db.fetch(FetchDescriptor<CompassRoutine>(predicate: #Predicate { !$0.paused && $0.next <= now }))
        guard !due.isEmpty else { return }
        var completed = Set<UUID>()
        var categories = Set<String>()
        if due.contains(where: { $0.requiredTaskID != nil }) {
            let finished = FetchDescriptor<CompassTask>(predicate: #Predicate { $0.isComplete })
            completed = Set(try db.fetch(finished).map(\.id))
        }
        if due.contains(where: { $0.requiredLogCategory != nil }) {
            let today = Calendar.current.startOfDay(for: now)
            let recent = FetchDescriptor<DailyRecord>(predicate: #Predicate { $0.created >= today && $0.created <= now })
            categories = Set(try db.fetch(recent).map(\.category))
        }
        // Leave next and history untouched on a failed prerequisite so the
        // next foreground check can run the same occurrence.
        for routine in due where routine.canRun(completed: completed, categories: categories) {
            var previous: UUID?
            for (offset,title) in routine.steps.enumerated() {
                let task = CompassTask(title: title, dueDate: now.addingTimeInterval(Double(offset + 1) * 900))
                let link = TaskPlan(taskID: task.id)
                link.prerequisiteID = previous
                db.insert(task)
                db.insert(link)
                previous = task.id
            }
            routine.history = Array((routine.history + [now]).suffix(30))
            if routine.interval == 0 { routine.paused = true }
            else { routine.next = try TaskProgress.nextDue(from:routine.next,every:routine.interval,now:now) }
        }
        if db.hasChanges { try db.save() }
    }
}

struct RoutineDesk: View {
    @Environment(\.modelContext) private var db
    @Query(sort: \CompassRoutine.next) private var routines: [CompassRoutine]
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Query(sort: \DailyRecord.created, order: .reverse) private var records: [DailyRecord]
    @State private var requiredTask: UUID?
    @State private var requiredLog: String?
    @State private var editing: CompassRoutine?
    @State private var title = ""
    @State private var steps = ""
    @State private var next = Date()
    @State private var interval = 1
    @State private var confirm = false
    @State private var message = ""
    private var items: [String] {
        steps.split(whereSeparator: { $0.isNewline }).map { $0.trimmingCharacters(in:.whitespaces) }.filter { !$0.isEmpty }
    }
    private var categories: [String] {
        let defaults = ["Expense", "Income", "Water (oz)", "Protein (g)", "Sleep (min)", "Training (min)",
                        "Mood (1–10)", "Journal", "Draft", "Work (min)", "Learning (min)", "Calories"]
        return Set(records.map(\.category)).union(defaults).sorted()
    }

    var body: some View {
        Form {
            Section("Create an ordered task list") {
                Menu("Use a template") {
                    Button("Morning") { title = "Morning"; steps = "Review today’s events\nChoose one priority\nBlock focus time" }
                    Button("Weekly review") { title = "Weekly review"; interval = 7; steps = "Review open tasks\nCheck upcoming bills\nPlan next week" }
                    Button("Photo shoot") { title = "Shoot"; interval = 0; steps = "Confirm shot list\nCheck gear\nBack up originals\nReview selects" }
                }
                TextField("Routine name",text:$title)
                TextField("One task per line",text:$steps,axis:.vertical).lineLimit(3...10)
                DatePicker("Start",selection:$next)
                Picker("Repeat",selection:$interval) {
                    Text("Once").tag(0)
                    Text("Daily").tag(1)
                    Text("Weekly").tag(7)
                }
                RoutineRequirements(tasks: tasks, categories: categories, task: $requiredTask, log: $requiredLog)
                Text("While Compass is unlocked, a due routine creates up to 12 linked tasks at 15-minute intervals. Missed runs combine into one. Deleting the routine leaves existing tasks intact.").font(.caption)
                Button("Review \(items.count) tasks") { confirm = true }
                    .disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || !(1...12).contains(items.count))
            }
            if !message.isEmpty { Text(message) }
            ForEach(routines) { routine in
                Section(routine.title) {
                    Text(routine.steps.joined(separator:" → "))
                    Text(routine.paused ? "Paused" : "Next · " + routine.next.formatted()).font(.caption)
                    if let id = routine.requiredTaskID {
                        let task = tasks.first { $0.id == id }
                        Label(task?.title ?? "Missing task • change requirements",
                              systemImage: task?.isComplete == true ? "checkmark.circle" : "circle")
                    }
                    if let category = routine.requiredLogCategory {
                        let logged = records.contains { $0.category == category && $0.created <= Date() && Calendar.current.isDateInToday($0.created) }
                        Label("Today • " + category, systemImage: logged ? "checkmark.circle" : "circle")
                    }
                    Button("Change requirements") { editing = routine }
                    DisclosureGroup("Recent runs · \(routine.history.count)") {
                        ForEach(routine.history.reversed(),id:\.self) { time in Text(time.formatted()) }
                    }
                    Button(routine.paused ? "Resume" : "Pause") { routine.paused.toggle(); save() }
                    Button("Remove routine",role:.destructive) { db.delete(routine); save() }
                }
            }
        }.navigationTitle("Routines")
        .sheet(item: $editing) { routine in
            RoutineRequirementEditor(routine: routine, tasks: tasks, categories: categories) { task, log in
                routine.requiredTaskID = task
                routine.requiredLogCategory = log
                _ = save()
                editing = nil
            }
        }
        .confirmationDialog("Schedule “\(title)” starting \(next.formatted())?",isPresented:$confirm,titleVisibility:.visible) {
            Button("Create routine") {
                let routine = CompassRoutine(title:title,steps:items,next:next,interval:interval)
                routine.requiredTaskID = requiredTask
                routine.requiredLogCategory = requiredLog
                db.insert(routine)
                if save() { title = ""; steps = ""; requiredTask = nil; requiredLog = nil }
            }
        } message: {
            Text(reviewText)
        }
    }

    private var reviewText: String {
        let name: String = tasks.first(where: { $0.id == requiredTask })?.title ?? "None"
        let log: String = requiredLog ?? "None"
        let ordered = items.joined(separator: " → ")
        return "\(ordered)\nCompleted task • \(name)\nToday’s log • \(log)"
    }
    @discardableResult private func save() -> Bool {
        do { try db.save() } catch { db.rollback(); message = error.localizedDescription; return false }
        do { try CompassRoutine.process(db.container); message = "" }
        catch { message = "Saved. Processing will retry. " + error.localizedDescription }
        return true
    }
}

private struct RoutineRequirements: View {
    let tasks: [CompassTask]
    let categories: [String]
    @Binding var task: UUID?
    @Binding var log: String?

    var body: some View {
        Picker("Completed task", selection: $task) {
            Text("No requirement").tag(nil as UUID?)
            if let task, !tasks.contains(where: { $0.id == task }) {
                Text("Missing task").tag(Optional(task))
            }
            ForEach(tasks) { row in
                Text(row.title + " • " + row.dueDate.formatted(date: .abbreviated, time: .omitted))
                    .tag(Optional(row.id))
            }
        }
        Picker("Today’s log entry", selection: $log) {
            Text("No requirement").tag(nil as String?)
            if let log, !categories.contains(log) { Text(log).tag(Optional(log)) }
            ForEach(categories, id: \.self) { Text($0).tag(Optional($0)) }
        }
        Text("A due routine waits for all selected conditions. A completed task stays satisfied across runs. The log entry must be dated today. Compass checks every minute while active.")
            .font(.caption)
    }
}

private struct RoutineRequirementEditor: View {
    let tasks: [CompassTask]
    let categories: [String]
    let save: (UUID?, String?) -> Void
    @State private var task: UUID?
    @State private var log: String?
    @Environment(\.dismiss) private var dismiss

    init(routine: CompassRoutine, tasks: [CompassTask], categories: [String],
         save: @escaping (UUID?, String?) -> Void) {
        self.tasks = tasks
        self.categories = categories
        self.save = save
        _task = State(initialValue: routine.requiredTaskID)
        _log = State(initialValue: routine.requiredLogCategory)
    }

    var body: some View {
        NavigationStack {
            Form {
                RoutineRequirements(tasks: tasks, categories: categories, task: $task, log: $log)
                Text("Saving may start a due routine immediately.").font(.caption)
                Button("Save and check requirements") { save(task, log) }
            }
            .navigationTitle("Requirements")
            .toolbar { Button("Cancel") { dismiss() } }
        }
    }
}
