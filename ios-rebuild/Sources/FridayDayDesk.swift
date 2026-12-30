import SwiftUI
import SwiftData
import EventKit

struct FridayDayDesk: View {
    @Environment(\.modelContext) private var db
    @EnvironmentObject private var googleAPI:CompassBackend
    @State private var includeGoogle = false
    @Query(sort:\CompassTask.dueDate) private var tasks:[CompassTask]
    @Query private var plans:[TaskPlan]
    @Query(sort:\CompassGoal.title) private var goals:[CompassGoal]
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Work (min)" }) private var work:[DailyRecord]
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Time correction" }) private var changes:[DailyRecord]
    @AppStorage("friday.similarEstimates") private var similar = false
    @State private var start = Date()
    @State private var end = Calendar.current.date(bySettingHour:20,minute:0,second:0,of:.now) ?? .now
    @State private var loaded = false
    @State private var busy:[DateInterval] = []
    @State private var gap = 5
    @State private var status = ""
    @State private var parent: UUID?
    @State private var title = ""
    @State private var due = Date().addingTimeInterval(3600)
    @State private var goal: UUID?
    @State private var store = EKEventStore()

    private var open: [CompassTask] { tasks.filter { !$0.isComplete } }
    private func schedule() -> [String] {
        guard start < end,end.timeIntervalSince(start) <= 86400 else { return [] }
        guard let options = try? PlanningOptions.read() else { return [PlanningOptions.Failure.damaged.localizedDescription] }
        let spans = options.unavailable(start) + options.unavailable(end) + busy
        let blocks = spans.map { DateInterval(start:$0.start.addingTimeInterval(-Double(options.buffer*60)),end:$0.end.addingTimeInterval(Double(options.buffer*60))) }
        let corrections = changes.sorted { $0.created > $1.created }.map { ($0.note,$0.amount) }
        let entries = work.map { ($0.note,$0.amount) }
        let details = Dictionary(plans.map { ($0.taskID,$0) }, uniquingKeysWith: { a,_ in a })
        let active = open.filter { $0.dueDate <= end }
        let ranked = active.sorted {
            let a = details[$0.id]?.priority ?? 1, b = details[$1.id]?.priority ?? 1
            return a == b ? $0.dueDate < $1.dueDate : a > b
        }
        var done = Set(tasks.filter(\.isComplete).map(\.id))
        var remaining = ranked
        var lines:[String] = []
        var cursor = start
        while let i = remaining.firstIndex(where: { done.isSuperset(of: details[$0.id]?.requirements ?? []) }) {
            let task = remaining.remove(at:i)
            let estimate = options.overrides[task.id] ?? FridayStrategy.correctedMinutes(task.title,corrections:corrections,generalize:similar) ?? FridayStrategy.estimatedMinutes(task.title,samples:entries)
            guard let block = FridayStrategy.slot(from:cursor,minutes:estimate,end:end,busy:blocks) else {
                lines.append("No room • \(task.title) • \(estimate) min")
                continue
            }
            let warning = block.end > task.dueDate ? " • past due time" : ""
            lines.append("\(block.start.formatted(date:.omitted,time:.shortened)) • \(task.title) • \(estimate) min" + warning)
            cursor = block.end.addingTimeInterval(Double(max(gap,options.buffer)*60))
            done.insert(task.id)
        }
        lines += remaining.map { "Blocked • " + $0.title }
        return lines
    }

    var body: some View {
        let lines = schedule()
        CompassForm("FridayDayDesk",["Day plan", "New milestone or subtask", "Project timelines"]) {
            let window = max(0,Int(end.timeIntervalSince(start)/60))
            VStack(alignment:.leading) {
                Text("Planning window").font(.caption)
                Text("\(window/60) h \(window%60) min").font(.title.monospacedDigit())
                Text("\(busy.count) calendar blocks loaded · \(gap) min between tasks")
            }.padding().compassCard().fridayLens(.deadline)
            Section("Day plan") {
                DatePicker("Start",selection:$start)
                DatePicker("Finish",selection:$end)
                Stepper("\(gap) min between tasks",value:$gap,in:0...30,step:5)
                Toggle("Include Google busy times",isOn:$includeGoogle)
                    .onChange(of:includeGoogle) { _,_ in busy = []; loaded = false }
                Button(includeGoogle ? "Reserve Apple and Google busy times" : "Reserve busy times from Apple Calendar") {
                    Task { await loadBusy() }
                }.disabled(start >= end || end.timeIntervalSince(start) > 86400)
                Text("\(busy.count) calendar blocks loaded. Estimates use coaching corrections, Work logs or title keywords. Due times stay unchanged.").font(.caption).fridayLens()
                if !loaded { Text("Preview excludes calendar events until loaded.").foregroundStyle(.orange) }
                if start >= end { Text("Choose a finish after the start.") }
                else if lines.isEmpty { Text("No open tasks due by the finish time.") }
                else {
                    ForEach(lines.indices,id:\.self) { i in Text(verbatim:lines[i]) }
                    Button("Save plan in Daily log") {
                        let context = ModelContext(db.container)
                        context.insert(DailyRecord("Day plan", start.formatted() + "\n" + lines.joined(separator:"\n"),0))
                        do { try context.save(); status = "Plan saved." } catch { status = error.localizedDescription }
                    }
                }
            }.id("Day plan")
            if !status.isEmpty { Text(status) }
            Section("New milestone or subtask") {
                Picker("Parent",selection:$parent) {
                    Text("Standalone milestone").tag(nil as UUID?)
                    ForEach(open) { task in Text(task.title).tag(Optional(task.id)) }
                }
                Picker("Project goal",selection:$goal) {
                    Text("Use parent’s project").tag(nil as UUID?)
                    ForEach(goals.filter { !$0.isComplete }) { item in Text(item.title).tag(Optional(item.id)) }
                }
                LifeFill(field:"priority",target:$title)
                TextField("Task title",text:$title).guideField("Task title",empty:title.isEmpty)
                DatePicker("Deadline",selection:$due)
                Text("A parent cannot be completed until its subtasks are finished.").font(.caption)
                Button("Save task") { addTask() }.disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || due <= Date())
            }.id("New milestone or subtask")
            Section("Project timelines") {
                ForEach(goals) { item in
                    DisclosureGroup(item.title) {
                        let ids = Set(plans.filter { $0.goalID == item.id }.map(\.taskID))
                        ForEach(tasks.filter { ids.contains($0.id) }) { task in
                            Label(task.dueDate.formatted() + " • " + task.title, systemImage:task.isComplete ? "checkmark.circle" : "circle")
                        }
                    }
                }
                ForEach(open) { task in
                    if let rule = plans.first(where:{ $0.taskID == task.id }), !rule.requirements.isEmpty {
                        DisclosureGroup("Prerequisites • " + task.title) {
                            ForEach(tasks.filter { rule.requirements.contains($0.id) }) { sub in
                                Label(sub.title,systemImage:sub.isComplete ? "checkmark.circle" : "circle")
                            }
                        }
                    }
                }
            }.id("Project timelines")
        }.pageIdentity("FridayDayDesk").navigationTitle("Day and projects")
        .task(id: start.description + end.description) {
            busy = []
            loaded = false
            if EKEventStore.authorizationStatus(for:.event) == .fullAccess { await loadBusy() }
        }
    }

    private func addTask() {
        let context = ModelContext(db.container)
        context.autosaveEnabled = false
        do {
            let items = try context.fetch(FetchDescriptor<CompassTask>())
            let rules = try context.fetch(FetchDescriptor<TaskPlan>())
            let task = CompassTask(title:title.trimmingCharacters(in:.whitespacesAndNewlines),dueDate:due)
            var project = goal
            if let parent {
                guard let item = items.first(where:{ $0.id == parent && !$0.isComplete }), due <= item.dueDate else {
                    throw TaskProgress.Problem("Choose an open parent and a deadline no later than its due time.")
                }
                let existing = rules.first(where:{ $0.taskID == parent })
                let rule = existing ?? TaskPlan(taskID:parent)
                if existing == nil { context.insert(rule) }
                project = project ?? rule.goalID
                if rule.prerequisiteID == nil { rule.prerequisiteID = task.id }
                else { rule.additionalPrerequisites = (rule.additionalPrerequisites ?? []) + [task.id] }
                try TaskProgress.validate(item,after:rule.requirements,plans:rules,tasks:items + [task],requireComplete:false)
            }
            context.insert(task)
            if let project { context.insert(TaskPlan(taskID:task.id,goal:project)) }
            try context.save()
            title = ""
            status = "Added to Planner."
        } catch { status = error.localizedDescription }
    }

    @MainActor private func loadBusy() async {
        do {
            guard try await store.requestFullAccessToEvents() else { status = "Allow Calendar access in Settings."; return }
            guard start < end, end.timeIntervalSince(start) <= 86400 else { return }
            guard !Task.isCancelled else { return }
            let buffer = Double(try PlanningOptions.read().buffer)*60
            let query = store.predicateForEvents(withStart:start.addingTimeInterval(-buffer),end:end.addingTimeInterval(buffer),calendars:nil)
            let originalStart = start, originalEnd = end, google = includeGoogle
            loaded = false
            busy = []
            var spans = store.events(matching:query).filter { $0.availability != .free && $0.endDate > $0.startDate }
                .map { DateInterval(start:$0.startDate,end:$0.endDate) }
            if google {
                let range = DateInterval(start:start.addingTimeInterval(-buffer),end:end.addingTimeInterval(buffer))
                spans += try await GoogleAgenda.occupied(googleAPI,in:range)
            }
            guard originalStart == start,originalEnd == end,google == includeGoogle,!Task.isCancelled else { return }
            busy = spans
            loaded = true
            status = "Busy times loaded for this plan."
        } catch { status = error.localizedDescription }
    }
}

struct FridayTimeAudit: View {
    @Environment(\.modelContext) private var db
    @Query(sort:\DailyRecord.created,order:.reverse) private var logs:[DailyRecord]
    @Query private var routines:[CompassRoutine]
    @State private var activity = ""
    @AppStorage("saved.FridayDayDesk.minutes") private var minutes = 30
    @AppStorage("saved.FridayDayDesk.cost") private var cost = 25
    @AppStorage("saved.FridayDayDesk.kind") private var kind = "Time lost"
    @State private var status = ""
    private func recent(_ start:Int, _ end:Int) -> [DailyRecord] {
        let origin = Calendar.current.startOfDay(for:.now)
        let a = Calendar.current.date(byAdding:.day,value:start,to:origin) ?? origin
        let b = Calendar.current.date(byAdding:.day,value:end,to:origin) ?? origin
        return logs.filter { $0.category == "Time lost" && $0.created >= a && $0.created < b && $0.created <= Date() }
    }
    var body: some View {
        let current = recent(-6,1)
        let previous = recent(-13,-6)
        let total = current.reduce(0.0) { $0 + Double($1.amount) }
        let before = previous.reduce(0.0) { $0 + Double($1.amount) }
        let grouped = Dictionary(grouping:current,by:{ $0.note.lowercased() }).mapValues { entries in entries.reduce(0.0) { $0 + Double($1.amount) } }
        let largest = grouped.max { $0.value < $1.value }
        let strategy = previous.isEmpty ? "Set a baseline" : total > before ? "Reduce interruptions" : "Protect the improvement"
        CompassForm("FridayTimeAudit",["Record time", "Last seven days", "Routine performance"]) {
            HStack {
                VStack(alignment:.leading) {
                    Text(kind).font(.caption)
                    Text("\(minutes / 60) h \(minutes % 60) min").monospacedDigit().font(.title)
                }
                Spacer()
                Image(systemName:kind == "Time lost" ? "hourglass" : "clock.badge.checkmark").font(.largeTitle)
            }.padding().compassCard().fridayLens()
            Section("Record time") {
                Picker("Type",selection:$kind) {
                    Text("Avoidable time").tag("Time lost")
                    Text("Productive work").tag("Work (min)")
                }
                TextField("Activity or task title",text:$activity).guideField("Activity or task title",empty:activity.isEmpty)
                Stepper("\(minutes) minutes",value:$minutes,in:5...480,step:5)
                Button("Log session") {
                    let context = ModelContext(db.container)
                    context.insert(DailyRecord(kind,activity,minutes))
                    do { try context.save(); activity = ""; status = "Saved." } catch { status = error.localizedDescription }
                }.disabled(activity.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
            }.id("Record time")
            Section("Last seven days") {
                Stepper("Value of an hour • $\(cost)",value:$cost,in:0...500,step:5)
                Text("Avoidable time • \(Int(total)) min vs \(Int(before)) min in the prior week")
                Text("Estimated opportunity cost • " + (total * Double(cost) / 60).formatted(.currency(code:"USD")))
                Text("Only includes sessions you recorded. This is a time valuation, not actual earnings.").font(.caption)
                if let largest {
                    Text("\(strategy) • \(largest.key) consumed \(Int(largest.value)) minutes.")
                    let focus = previous.isEmpty ? "Measure the next session" : total > before ? "Silence distractions before starting" : "Reuse your most effective routine"
                    let titles = [focus, "Set a time limit for " + String(largest.key.prefix(55)), "Check progress and record minutes saved"]
                    ForEach(titles,id:\.self) { Text($0) }
                    Button("Add improvement plan to Planner") {
                        do { status = try ActionPlan.chain(titles,minutes:30).apply(ModelContext(db.container)) }
                        catch { status = error.localizedDescription }
                    }
                    Text("Three linked tasks spaced 30 minutes apart starting now.").font(.caption)
                }
            }.id("Last seven days")
            Text(status)
            Section("Routine performance") {
                ForEach(routines) { routine in
                    let runs = routine.history.filter { $0 > Date().addingTimeInterval(-604800) }.count
                    NavigationLink {
                        RoutineReview(routine:routine)
                    } label: {
                        VStack(alignment:.leading) {
                            Text(routine.title)
                            Text("\(runs) runs in seven days • " + (runs == 0 ? "Review triggers and timing" : "Review steps and remove duplication")).font(.caption).fridayLens()
                        }
                    }
                }
            }.id("Routine performance")
        }.pageIdentity("FridayTimeAudit").navigationTitle("Time audit")
    }
}
