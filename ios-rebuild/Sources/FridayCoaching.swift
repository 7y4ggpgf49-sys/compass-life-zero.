import SwiftUI
import SwiftData

@MainActor enum FridayCoach {
    static func make(db:ModelContext,budget:Int=60,pause:Int=5,focus:String="",custom:[String]=[]) throws -> FridayAdvisor.Schedule {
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
                input.append(.init(id:task.id,title:task.title,due:task.dueDate,priority:rule?.priority ?? 1,requirements:required,minutes:duration(task.title)))
            }
        } else {
            for clause in custom {
                let requirements = input.last.map { [$0.id] } ?? []
                input.append(.init(id:UUID(),title:clause,due:.distantFuture,priority:1,requirements:requirements,minutes:duration(clause)))
            }
        }
        return FridayAdvisor.schedule(input,start:.now,budget:budget,pause:pause,focus:focus,shortFirst:UserDefaults.standard.bool(forKey:"friday.quickFirst"))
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
        guard !plan.timeline.isEmpty else { return plan.warnings.first ?? "No open tasks." }
        return "With five minutes between tasks, try this order. " + plan.timeline.map { "\($0.task.title), \($0.task.minutes) minutes." }.joined(separator:" ") + " " + (plan.warnings.first ?? "")
    }
}

struct FridayCoaching: View {
    @Environment(\.modelContext) private var db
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
                Text("Optimize open tasks or enter ordered steps. Friday checks prerequisites, estimated work, breaks and deadlines. Calendar availability is not checked.").font(.caption)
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
                Section("Last plan • \(plan.remaining) minutes free") {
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
                Text("Try asking Friday “Plan my next hour”. The voice plan uses five-minute breaks.").font(.caption)
            }.id("Teach Friday")
        }.pageIdentity("FridayCoaching").navigationTitle("Offline coach")
    }
}
