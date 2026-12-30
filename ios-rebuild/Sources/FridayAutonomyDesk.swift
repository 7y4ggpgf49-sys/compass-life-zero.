import SwiftUI
import SwiftData

@MainActor enum FridayRiskInspection {
    static func check(_ context:ModelContext) throws -> [FridayDiagnostics.Risk] {
        try check(tasks:context.fetch(FetchDescriptor<CompassTask>()),plans:context.fetch(FetchDescriptor<TaskPlan>()),
                  logs:context.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Work (min)" || $0.category == "Time correction" })))
    }

    static func check(tasks:[CompassTask],plans:[TaskPlan],logs:[DailyRecord]) -> [FridayDiagnostics.Risk] {
        let settings = Dictionary(plans.map { ($0.taskID,$0) },uniquingKeysWith:{ first,_ in first })
        let completed = Set(tasks.filter(\.isComplete).map(\.id))
        let samples = logs.filter { $0.category == "Work (min)" }.map { ($0.note,$0.amount) }
        let corrections = logs.filter { $0.category == "Time correction" && (1...480).contains($0.amount) }.sorted { $0.created > $1.created }.map { ($0.note,$0.amount) }
        let similar = UserDefaults.standard.bool(forKey:"friday.similarEstimates")
        let work = tasks.filter { !$0.isComplete }.map { task in
            let learned = FridayStrategy.correctedMinutes(task.title, corrections:corrections, generalize:similar)
            let minutes = learned ?? FridayStrategy.estimatedMinutes(task.title,samples:samples)
            return FridayDiagnostics.Work(id:task.id,title:task.title,due:task.dueDate,minutes:minutes,requires:settings[task.id]?.requirements ?? [])
        }
        return FridayDiagnostics.risks(work,completed:completed,now:.now)
    }

    static func priorities(_ context:ModelContext, today:Bool) throws -> [SpokenAction] {
        let tasks = try context.fetch(FetchDescriptor<CompassTask>(sortBy:[SortDescriptor(\.dueDate)]))
        let rules = try context.fetch(FetchDescriptor<TaskPlan>())
        let now = Date()
        var commands:[SpokenAction] = []
        for task in tasks where !task.isComplete {
            guard today ? Calendar.current.isDateInToday(task.dueDate) : task.dueDate < now.addingTimeInterval(86400) else { continue }
            let plan = rules.first { $0.taskID == task.id }
            guard plan?.priority != 2 else { continue }
            do { try TaskProgress.validate(task,after:plan?.requirements ?? [],plans:rules,tasks:tasks,requireComplete:true) }
            catch { continue }
            commands.append(.prioritize(task.title))
            if commands.count == 5 { break }
        }
        return commands
    }
}

struct FridayAutonomyDesk: View {
    @Environment(\.modelContext) private var db
    @AppStorage("recovery.pause.automation") private var paused = false
    @AppStorage("friday.independent") private var independent = false
    @AppStorage("friday.independent.edits") private var edits = false
    @AppStorage("friday.independent.projects") private var projects = false
    @AppStorage("friday.independent.drafts") private var drafts = false
    @AppStorage("friday.independent.limit") private var limit = 6
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Friday actions" || $0.category == "Friday approval" },sort:\DailyRecord.created,order:.reverse) private var history:[DailyRecord]
    @State private var confirm = false
    @State private var issues:[FridayDiagnostics.Risk] = []
    @State private var status = ""

    var body: some View {
        CompassForm("FridayAutonomyDesk",["Independent actions", "Try asking Friday", "Task risks", "Independent changes"]) {
            Section("Automation safety") {
                if paused {
                    Label("Automatic runs paused",systemImage:"pause.circle")
                    Button("Resume automatic runs") { Stability.pause(.automation,false) }
                } else {
                    Button("Stop automatic runs",role:.destructive) { Stability.pause(.automation,true) }
                }
                Text("Pauses independent edits, scheduled routines and automatic recovery. Manual approvals still work. Already committed changes and external requests cannot be recalled.").font(.footnote)
                NavigationLink("Review retries") { WorkflowRecoveryDesk() }
            }
            Section("Independent actions") {
                Text("Allow Friday to create local Planner tasks from direct requests while Compass is unlocked. Select any additional permissions below. These changes may sync. A receipt is saved in Daily log, including task names and draft text.")
                Toggle("Create tasks without confirmation",isOn:Binding(get:{ independent },set:{ value in
                    if value { confirm = true }
                    else { independent = false; edits = false; projects = false; drafts = false }
                }))
                Group {
                    Toggle("Rename, prioritize and reschedule",isOn:$edits)
                    Toggle("Create goals and link tasks",isOn:$projects)
                    Toggle("Save Studio drafts",isOn:$drafts)
                    Stepper("Limit per request • \(limit) actions",value:$limit,in:1...20)
                }.disabled(!independent)
                Text("If one step needs approval, Friday reviews the entire request. Financial and health entries, completions, journal entries, external changes and AI-generated plans stay subject to confirmation. Shortcuts and custom phrases do not use these permissions.").font(.caption)
            }.id("Independent actions")
            Section("Try asking Friday") {
                Text("Build project Launch with outline then draft then review")
                Text("This creates a goal, three linked tasks at 30-minute intervals, and two prerequisites. A total of nine changes.").font(.caption)
                Text("Rename task Outline to Sketch then prioritize it")
                Text("Move task Sketch to tomorrow at 9 AM")
                Text("Save Studio draft First chapter ideas")
                Text("Create habit Walk then check in for habit Walk")
                Text("Follow up with Alex tomorrow at noon")
                Text("Open tasks then add task Call Sam")
                Text("Read my workload")
                Text("Read my bills")
                Text("Turn on animations")
                Text("Scan for problems")
                Text("Prioritize urgent tasks")
                Text("Prioritization covers up to five unblocked tasks overdue or due within 24 hours.").font(.caption)
            }.id("Try asking Friday")
            Section("Task risks") {
                Button("Refresh checks") { refresh() }
                Text(status)
                ForEach(issues.indices,id:\.self) { i in
                    VStack(alignment:.leading) {
                        Text(issues[i].reason)
                        Text(issues[i].solution).font(.caption)
                    }
                }
                NavigationLink("Check task links and priorities") { ProgressDesk() }
                NavigationLink("Adjust time estimates") { FridayCoaching() }
            }.id("Task risks")
            Section("Local action history") {
                Text("Saved batches only. A receipt counts committed changes, not confirmed outcomes or time saved.").font(.caption)
                LabeledContent("Independent batches",value:String(history.filter{$0.category == "Friday actions"}.count))
                LabeledContent("Approved batches",value:String(history.filter{$0.category == "Friday approval"}.count))
                if history.isEmpty { Text("No receipts saved.") }
                ForEach(history) { record in
                    DisclosureGroup(record.created.formatted() + " • \(record.amount) changes") {
                        Text(record.category == "Friday approval" ? "Approved" : "Independent").font(.caption)
                        Text(verbatim:record.note).textSelection(.enabled)
                    }
                }
            }.id("Independent changes")
        }
        .pageIdentity("FridayAutonomyDesk").navigationTitle("Friday permissions")
        .onAppear { refresh() }
        .confirmationDialog("Allow independent local task creation for direct typed or spoken requests?",isPresented:$confirm,titleVisibility:.visible) {
            Button("Allow on this device") { independent = true }
            Button("Cancel",role:.cancel) {}
        }
    }

    private func refresh() {
        do {
            issues = try FridayRiskInspection.check(db)
            status = issues.isEmpty ? "No deadline, duplicate name or dependency conflicts detected." : "\(issues.count) potential issues"
        } catch { status = error.localizedDescription }
    }
}
