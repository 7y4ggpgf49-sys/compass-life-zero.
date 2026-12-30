import SwiftData
import SwiftUI
import UIKit

@Model final class CompassRoutine {
    var id: UUID
    var title: String
    var steps: [String]
    var next: Date
    var interval: Int
    var paused: Bool
    var history: [Date]
    var manualOnly: Bool?
    var policyData: Data?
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

    @MainActor static func process(_ container: ModelContainer, now: Date = .now, approved: UUID? = nil, backgroundIDs: Set<String>? = nil) throws {
        guard approved != nil || Stability.Service.automation.enabled else { return }
        let db = ModelContext(container)
        db.autosaveEnabled = false
        let due = try db.fetch(FetchDescriptor<CompassRoutine>(predicate: #Predicate { !$0.paused && $0.next <= now }))
        guard !due.isEmpty else { return }
        var completed = Set<UUID>()
        var categories = Set<String>()
        if due.contains(where: { $0.requiredTaskID != nil || $0.policyData != nil }) {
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
        let engine = WorkflowRecovery.shared
        for routine in due where routine.canRun(completed: completed, categories: categories) {
            try Task.checkCancellation()
            if let backgroundIDs, !backgroundIDs.contains(routine.id.uuidString) { continue }
            if let approved { guard routine.id == approved else { continue } }
            else if routine.manualOnly == true || UserDefaults.standard.bool(forKey:"compass.pauseRoutines") { continue }
            let job = routine.id.uuidString
            guard approved != nil || engine.eligible(job,now) else { continue }
            do {
            var policy = try RoutinePolicy.read(routine.policyData)
            guard backgroundIDs == nil || policy.eventName.isEmpty ||
                RoutineRefresh.calendarAllowed.contains(routine.id.uuidString) else { continue }
            guard policy.sequential != true else { continue }
            guard try RoutineCheck.waiting(routine,policy:policy,db:db,now:now,completed:completed) == nil else { continue }
            policy.previous = []
            var previous: UUID?
            for (offset,title) in routine.steps.enumerated() {
                let task = CompassTask(title: title, dueDate: now.addingTimeInterval(Double((offset + 1) * policy.spacing) * 60))
                let link = TaskPlan(taskID: task.id, goal:policy.goal, priority:policy.highPriority ? 2 : 1)
                policy.previous.append(task.id)
                link.prerequisiteID = previous
                db.insert(task)
                db.insert(link)
                previous = task.id
            }
            routine.policyData = try JSONEncoder().encode(policy)
            routine.history = Array((routine.history + [now]).suffix(30))
            if routine.interval == 0 { routine.paused = true }
            else { routine.next = try TaskProgress.nextDue(from:routine.next,every:routine.interval,now:now) }
            try Task.checkCancellation()
            if backgroundIDs != nil {
                guard UIApplication.shared.isProtectedDataAvailable, UIApplication.shared.applicationState == .background,
                      !UserDefaults.standard.bool(forKey:"compass.pauseRoutines") else { db.rollback(); return }
            }
            if db.hasChanges { try db.save() }
            if engine.delays[job] != nil { engine.reset(job) }
            } catch {
                db.rollback()
                if error is CancellationError { throw error }
                engine.failed(job,now)
                if approved != nil { throw error }
            }
        }
    }
}

struct RoutineDesk: View {
    @Environment(\.modelContext) private var db
    @AppStorage("routine.shelf") private var shelf = 0
    @Query(sort: \CompassRoutine.next) private var routines: [CompassRoutine]
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Query(sort: \DailyRecord.created, order: .reverse) private var records: [DailyRecord]
    @State private var requiredTask: UUID?
    @State private var requiredLog: String?
    @State private var removing: CompassRoutine?
    @State private var editing: CompassRoutine?
    @State private var title = ""
    @State private var steps = ""
    @State private var next = Date()
    @State private var interval = 1
    @State private var sequential = false
    @State private var startPaused = false
    @AppStorage("compass.pauseRoutines") private var pauseAll = false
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
        CompassForm {
            NavigationLink("Failed runs and retries") { WorkflowRecoveryDesk() }
            Section("Create an ordered task list") {
                Toggle("Pause all automatic runs",isOn:$pauseAll)
                Menu("Use a template") {
                    Button("Morning") { title = "Morning"; steps = "Review today’s events\nChoose one priority\nBlock focus time" }
                    Button("Weekly review") { title = "Weekly review"; interval = 7; steps = "Review open tasks\nCheck upcoming bills\nPlan next week" }
                    Button("Photo shoot") { title = "Shoot"; interval = 0; steps = "Confirm shot list\nCheck gear\nBack up originals\nReview selects" }
                }
                LifeFill(field:"routine",target:$title)
                TextField("Routine name",text:$title).guideField("Routine name",empty:title.isEmpty)
                TextField("One task per line",text:$steps,axis:.vertical).lineLimit(3...10)
                DatePicker("Start",selection:$next)
                Menu("Assign routine period") {
                    ForEach([8,12,18,21],id:\.self) { hour in
                        Button("\(hour):00") { next = Calendar.current.date(bySettingHour:hour,minute:0,second:0,of:next) ?? next }
                    }
                }
                Picker("Repeat",selection:$interval) {
                    Text("Once").tag(0)
                    Text("Daily").tag(1)
                    Text("Weekly").tag(7)
                }
                RoutineRequirements(tasks: tasks, categories: categories, task: $requiredTask, log: $requiredLog)
                Text("While Compass is unlocked, a due routine creates up to 12 linked tasks. The default is 15 minutes per step. Missed runs combine into one. Deleting the routine leaves existing tasks intact.").font(.caption)
                if interval == 0 { Toggle("Approve each step after the prior task is finished",isOn:$sequential) }
                Toggle("Start paused to configure run rules",isOn:$startPaused)
                Button("Review \(items.count) tasks") { confirm = true }
                    .disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || !(1...12).contains(items.count))
            }
            if !message.isEmpty { Text(message) }
            Picker("Automation queue",selection:$shelf) {
                Text("All").tag(0)
                Text("Scheduled").tag(1)
                Text("Paused").tag(2)
            }.pickerStyle(.segmented)
            if routines.isEmpty { Text("Add an ordered list to schedule your first routine.").foregroundStyle(.secondary) }
            ForEach(routines.filter { shelf == 0 || $0.paused == (shelf == 2) }) { routine in
                Section(routine.title) {
                    Text(routine.steps.joined(separator:" → "))
                    Text(routine.paused ? "Paused" : "Next · " + routine.next.formatted()).font(.caption).fridayLens()
                    if let id = routine.requiredTaskID {
                        let task = tasks.first { $0.id == id }
                        Label(task?.title ?? "Missing task • change requirements",
                              systemImage: task?.isComplete == true ? "checkmark.circle" : "circle")
                    }
                    if let category = routine.requiredLogCategory {
                        let logged = records.contains { $0.category == category && $0.created <= Date() && Calendar.current.isDateInToday($0.created) }
                        Label("Today • " + category, systemImage: logged ? "checkmark.circle" : "circle")
                    }
                    NavigationLink("Preview dates, run or repair") { RoutineReview(routine:routine) }
                    NavigationLink("Run rules and conditions") { RoutineRules(routine:routine) }
                    Button("Change requirements") { editing = routine }
                    DisclosureGroup("Recent runs · \(routine.history.count)") {
                        ForEach(routine.history.reversed(),id:\.self) { time in Text(time.formatted()) }
                    }
                    if !routine.paused {
                        Button("Snooze one hour") {
                            routine.next = max(routine.next,Date()).addingTimeInterval(3600)
                            save()
                        }
                        if routine.interval > 0 {
                            Button("Skip next occurrence") {
                                do {
                                    routine.next = try TaskProgress.nextDue(from:routine.next,every:routine.interval,now:Date())
                                    save()
                                } catch { message = error.localizedDescription }
                            }
                        }
                    }
                    Button(routine.paused ? "Resume" : "Pause") { routine.paused.toggle(); save() }
                    Button("Remove routine",role:.destructive) { removing = routine }
                }
            }
        }.pageIdentity("RoutineDesk").navigationTitle("Routines")
        .onChange(of: pauseAll) { _,_ in RoutineRefresh.schedule() }
        .alert("Remove this routine?",isPresented:Binding(get:{ removing != nil },set:{ if !$0 { removing = nil } }),presenting:removing) { item in
            Button("Remove",role:.destructive) { let id = item.id; db.delete(item); if save() { RoutineRefresh.set(id,enabled:false) } }
            Button("Cancel",role:.cancel) {}
        } message: { _ in
            Text("Created tasks stay. Other routines that require this one will wait until their rules change.")
        }
        .orbitSheet(item: $editing) { routine in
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
                if sequential && interval == 0 {
                    var policy = RoutinePolicy()
                    policy.sequential = true
                    do { routine.policyData = try JSONEncoder().encode(policy) }
                    catch { message = error.localizedDescription; return }
                    routine.manualOnly = true
                }
                routine.paused = startPaused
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
            CompassForm {
                VStack(alignment:.leading,spacing:8) {
                    Label(task == nil ? "No required task" : (tasks.first { $0.id == task }?.title ?? "Missing task"),systemImage:"checklist")
                    Label(log ?? "No required log",systemImage:"book")
                    Button("Clear both requirements") { task = nil; log = nil }
                        .disabled(task == nil && log == nil)
                }.padding().compassCard()
                RoutineRequirements(tasks: tasks, categories: categories, task: $task, log: $log)
                Text("Saving may start a due routine immediately.").font(.caption)
                Button("Save and check requirements") { save(task, log) }
            }
            .pageIdentity("RoutineRequirementEditor").navigationTitle("Requirements")
            .toolbar { Button("Cancel") { dismiss() } }
        }
    }
}
