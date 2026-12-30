import SwiftUI
import SwiftData
import EventKit

@MainActor enum FridayCoach {
    static func make(db:ModelContext,budget:Int=60,pause:Int=5,focus:String="",custom:[String]=[]) throws -> FridayAdvisor.Schedule {
        guard (1...480).contains(budget) else { throw PlanningOptions.Failure.damaged }
        let options = try PlanningOptions.read()
        let start = Date(), end = start.addingTimeInterval(Double(budget*60))
        let pad = Double(options.buffer * 60)
        var busy:[DateInterval] = []
        let configured = UserDefaults.standard.object(forKey:PlanningOptions.key) != nil
        if configured {
            busy = options.unavailable(start)
            if !Calendar.current.isDate(start,inSameDayAs:end) { busy += options.unavailable(end) }
        }
        let checkCalendar = UserDefaults.standard.bool(forKey:"friday.coach.calendar")
        if checkCalendar {
            guard EKEventStore.authorizationStatus(for:.event) == .fullAccess else {
                throw TaskProgress.Problem("Calendar checks are enabled. Allow full Calendar access in Settings or turn off the check in Coaching.")
            }
            let store = EKEventStore()
            let predicate = store.predicateForEvents(withStart:start.addingTimeInterval(-pad),end:end.addingTimeInterval(pad),calendars:nil)
            busy += store.events(matching:predicate).compactMap { event -> DateInterval? in
                guard event.availability != .free,event.status != .canceled,let a = event.startDate,let b = event.endDate,b > a else { return nil }
                return DateInterval(start:a,end:b)
            }
        }
        let blocked = busy.map { DateInterval(start:$0.start.addingTimeInterval(-pad),end:$0.end.addingTimeInterval(pad)) }
        let tasks = try db.fetch(FetchDescriptor<CompassTask>())
        let plans = try db.fetch(FetchDescriptor<TaskPlan>())
        let logs = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Work (min)" || $0.category == "Time correction" },sortBy:[SortDescriptor(\.created,order:.reverse)]))
        let rules = Dictionary(plans.map { ($0.taskID,$0) },uniquingKeysWith:{ a,_ in a })
        let completed = Set(tasks.filter(\.isComplete).map(\.id))
        let work = logs.filter { $0.category == "Work (min)" }.map { ($0.note,$0.amount) }
        let corrections = logs.filter { $0.category == "Time correction" }.map { ($0.note,$0.amount) }
        let generalize = UserDefaults.standard.bool(forKey:"friday.similarEstimates")
        func duration(_ title:String) -> Int {
            FridayStrategy.correctedMinutes(title,corrections:corrections,generalize:generalize)
                ?? FridayStrategy.estimatedMinutes(title,samples:work)
        }
        var input: [FridayAdvisor.Candidate] = []
        if custom.isEmpty {
            for task in tasks where !task.isComplete {
                let rule = rules[task.id]
                let required = (rule?.requirements ?? []).filter { !completed.contains($0) }
                input.append(.init(id:task.id,title:task.title,due:task.dueDate,priority:rule?.priority ?? 1,requirements:required,minutes:options.overrides[task.id] ?? duration(task.title)))
            }
        } else {
            for clause in custom {
                let requirements = input.last.map { [$0.id] } ?? []
                input.append(.init(id:UUID(),title:clause,due:.distantFuture,priority:1,requirements:requirements,minutes:duration(clause)))
            }
        }
        var plan = FridayAdvisor.schedule(input,start:start,budget:budget,pause:max(pause,options.buffer),focus:focus,shortFirst:UserDefaults.standard.bool(forKey:"friday.quickFirst"),busy:blocked)
        if !checkCalendar { plan.warnings.append("Calendar was not checked. Enable it in Coaching to use Apple Calendar busy times.") }
        return plan
    }
    static func spoken(_ question:String, db:ModelContext) throws -> String? {
        let normalized = SpokenAction.normalized(question).lowercased()
        if ["read my alerts","read my notifications","read my unread alerts"].contains(normalized) {
            let unread = AlertHub.shared.archive.history.filter { !$0.read }
            guard !unread.isEmpty else { return "No unread Compass alerts in history." }
            return unread.prefix(8).map { $0.plan.kind.label + ". " + $0.plan.title }.joined(separator:"\n")
        }
        guard ["plan my next hour","what can i finish in an hour","coach my next hour"].contains(normalized) else { return nil }
        let plan = try make(db:db)
        guard !plan.timeline.isEmpty else { return (["No tasks scheduled."] + Array(plan.warnings.prefix(2))).joined(separator:" ") }
        let steps = plan.timeline.map { item in
            let start = item.end.addingTimeInterval(-Double(item.task.minutes*60))
            return start.formatted(date:.omitted,time:.shortened) + " • " + item.task.title + ", \(item.task.minutes) minutes."
        }
        return (["Suggested plan."] + steps + Array(plan.warnings.prefix(3))).joined(separator:" ")
    }
}

struct FridayCoaching: View {
    @Environment(\.modelContext) private var db
    @AppStorage("friday.coach.calendar") private var checkCalendar = false
    @AppStorage("friday.quickFirst") private var quick = false
    @AppStorage("friday.coach.pause") private var pause = 5
    @AppStorage("friday.coach.budget") private var budget = 60
    @State private var focus = ""
    @State private var custom = ""
    @AppStorage("friday.similarEstimates") private var similar = false
    @State private var correction = ""
    @State private var minutes = 30
    @State private var status = ""
    @State private var plan: FridayAdvisor.Schedule?
    @State private var saveable = false
    var body: some View {
        CompassForm("FridayCoaching",["Offline coaching", "Teach Friday"]) {
            Section("Offline coaching") {
                Toggle("Respect Apple Calendar busy times",isOn:$checkCalendar)
                    .onChange(of:checkCalendar) { _,_ in plan = nil; saveable = false }
                Text("Uses your saved planner hours, travel gap and task estimates. Calendar checks require full access. Google calendars are included only if visible in Apple Calendar.").font(.caption)
                NavigationLink("Calendar access") { NativeCalendarScreen() }
                Text("Optimize open tasks or enter ordered steps. Friday checks prerequisites, estimated work, breaks and deadlines.").font(.caption)
                TextField("Optional focus or goal",text:$focus).guideField("Optional focus or goal",empty:focus.isEmpty)
                TextField("Optional • outline then draft then revise",text:$custom,axis:.vertical)
                Stepper("Available • \(budget) minutes",value:$budget,in:15...480,step:15)
                Stepper("Breaks • \(pause) minutes",value:$pause,in:0...30,step:5)
                Toggle("Favor quick wins",isOn:$quick)
                Text("Urgent work takes priority. Focus matches and priority levels affect the order. Corrections override estimates for the same title.").font(.caption)
                Button("Build plan from now") {
                    let clauses = FridayAdvisor.clauses(custom)
                    plan = nil
                    guard custom.isEmpty || !clauses.isEmpty else { status = "Use 1–15 different short titles separated by then. No links."; return }
                    do {
                        plan = try FridayCoach.make(db:db,budget:budget,pause:pause,focus:focus,custom:clauses)
                        saveable = !custom.isEmpty && plan?.timeline.count == clauses.count
                        status = ""
                    } catch { status = error.localizedDescription }
                }
            }.id("Offline coaching")
            if !status.isEmpty { Text(status) }
            if let plan {
                Section("Last plan • \(plan.remaining) minutes available after the plan") {
                    ForEach(plan.timeline) { item in
                        VStack(alignment:.leading) {
                            Text(item.task.title).font(.headline).fridayLens(.deadline)
                            Text("\(item.task.minutes) minutes • finish \(item.end.formatted())")
                            Text(item.reason).font(.caption)
                            Button("Correct estimate") { correction = item.task.title; minutes = item.task.minutes }
                        }.buttonStyle(.borderless)
                    }
                    if plan.timeline.isEmpty { Text("No tasks fit the current constraints.") }
                    if saveable {
                        Button("Save displayed linked tasks to Planner") {
                            let steps = plan.timeline.enumerated().map { i,item in ActionPlan.Step(title:item.task.title,due:item.end,depends:i > 0) }
                            do { status = try ActionPlan(steps:steps).apply(ModelContext(db.container)); saveable = false }
                            catch { status = error.localizedDescription }
                        }
                    }
                    ForEach(plan.warnings.indices,id:\.self) { index in Text(plan.warnings[index]) }
                }
            }
            Section("Teach Friday") {
                Toggle("Learn from similar tasks",isOn:$similar)
                Text("Day plans, risk checks and coaching can use two or more matching corrections when their estimates agree within 20%. An exact correction always wins.").font(.caption)
                TextField("Exact title to correct",text:$correction).guideField("Exact title to correct",empty:correction.isEmpty)
                Stepper("Realistic duration • \(minutes) min",value:$minutes,in:1...480)
                Button("Remember corrected duration") {
                    let context = ModelContext(db.container)
                    context.insert(DailyRecord("Time correction",correction.trimmingCharacters(in:.whitespacesAndNewlines),minutes))
                    do { try context.save(); status = "Rebuild the plan to apply this estimate. Remove the correction in Daily log to undo." }
                    catch { status = error.localizedDescription }
                }.disabled(correction.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                Text("Try asking Friday “Plan my next hour”. Voice plans leave at least five minutes between tasks.").font(.caption)
            }.id("Teach Friday")
        }.pageIdentity("FridayCoaching").navigationTitle("Offline coach")
    }
}
