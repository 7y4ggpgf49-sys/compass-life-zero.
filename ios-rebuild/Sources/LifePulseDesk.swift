import SwiftUI
import SwiftData
import Charts

@MainActor extension LifePulse {
    static func priorities(tasks:[CompassTask],plans:[TaskPlan],now:Date) -> Focus {
        let rules = Dictionary(grouping:plans,by:\.taskID)
        let items:[Item] = tasks.map { task in
            let matches = rules[task.id] ?? []
            let rule = matches.first
            // Conflicting sidecars must be repaired before recommending the task.
            return Item(id:task.id,title:task.title,due:task.dueDate,priority:rule?.priority ?? 1,
                        done:task.isComplete,requires:matches.count > 1 ? [task.id] : (rule?.requirements ?? []),goal:rule?.goalID)
        }
        return focus(items,now:now)
    }
    static func priorities(_ db:ModelContext) throws -> Focus {
        try priorities(tasks:db.fetch(FetchDescriptor<CompassTask>()),plans:db.fetch(FetchDescriptor<TaskPlan>()),now:.now)
    }
    static func review(_ db:ModelContext,days:Int,money:Bool,health:Bool) throws -> [Trend] {
        try review(db,days:days,only:Measure.allCases.filter { (!$0.money || money) && (!$0.health || health) })
    }
    static func review(_ db:ModelContext,days:Int,only kinds:[Measure]) throws -> [Trend] {
        let now = Date(), cal = Calendar.current
        guard (1...31).contains(days),let start = cal.date(byAdding:.day,value:-2*days,to:cal.startOfDay(for:now)) else {
            throw CocoaError(.coderInvalidValue)
        }
        let names = kinds.map(\.rawValue)
        let query = FetchDescriptor<DailyRecord>(predicate:#Predicate {
            $0.created >= start && $0.created < now && names.contains($0.category)
        })
        let samples = try db.fetch(query).compactMap { row -> Sample? in
            guard let kind = Measure(rawValue:row.category) else { return nil }
            return Sample(kind:kind,date:row.created,value:row.amount)
        }
        var targets:[Measure:Int] = [:]
        for kind in kinds {
            if let key = kind.targetKey { targets[kind] = UserDefaults.standard.integer(forKey:key) }
        }
        return trends(samples,days:days,now:now,calendar:cal,targets:targets)
    }
}

struct LifePulseLink:View {
    @Query private var tasks:[CompassTask]
    @Query private var plans:[TaskPlan]
    var body:some View {
        TimelineView(.everyMinute) { time in
            let focus = LifePulse.priorities(tasks:tasks,plans:plans,now:time.date)
            NavigationLink { LifePulseDesk() } label: {
                VStack(alignment:.leading,spacing:8) {
                    Label("Next move",systemImage:"arrow.triangle.branch").font(.headline)
                    Text(focus.summary).foregroundStyle(.primary).multilineTextAlignment(.leading)
                    Label("Review progress",systemImage:"chart.line.uptrend.xyaxis").font(.subheadline)
                }.frame(maxWidth:.infinity,alignment:.leading).padding().compassCard().fridayLens()
            }.buttonStyle(.plain)
        }
    }
}

struct LifePulseDesk:View {
    @Environment(\.modelContext) private var db
    @Environment(\.scenePhase) private var phase
    @AppStorage("pulse.period") private var days = 7
    @AppStorage("pulse.finance") private var money = false
    @AppStorage("pulse.health") private var health = false
    @State private var refresh = 0
    @State private var error = ""
    @State private var results:[LifePulse.Trend] = []
    @State private var loaded = false
    @Query private var tasks:[CompassTask]
    @Query private var plans:[TaskPlan]
    private var key:String { "\(days)-\(money)-\(health)-\(refresh)-\(phase == .active)" }
    var body:some View {
        List {
            Section("Next move") {
                TimelineView(.everyMinute) { time in
                    Text(LifePulse.priorities(tasks:tasks,plans:plans,now:time.date).summary)
                }
                NavigationLink("Plan the next hour") { FridayCoaching() }
                NavigationLink("Review dependencies and permissions") { FridayAutonomyDesk() }
                NavigationLink("Goal milestones") { GoalDesk() }
            }
            Section("Compare complete days") {
                Picker("Period",selection:$days) {
                    Text("Yesterday").tag(1)
                    Text("7 days").tag(7)
                    Text("30 days").tag(30)
                }.pickerStyle(.segmented)
                Toggle("Include spending and income",isOn:$money)
                if money { NavigationLink("Compare a job, course or housing change") { CashOutlook() } }
                Toggle("Include health and training",isOn:$health)
                Text("These choices apply to this local review only. Totals compare equal periods ending yesterday. Health uses averages of recorded days. Missing days stay unknown.").font(.footnote)
            }
            if !error.isEmpty {
                Text(error)
                Button("Try again") { refresh += 1 }
            } else if !loaded {
                ProgressView("Reading local entries")
            } else if results.isEmpty {
                Section { Text("No matching entries in either period. Add work or learning time, or choose another source.") }
            } else {
                ForEach(results.filter { (!$0.kind.health || health) && (!$0.kind.money || money) }) { trend in
                    trendSection(trend)
                }
            }
            Section("Next steps") {
                NavigationLink("Log time") { DailyBook(category:"Work (min)") }
                NavigationLink("Reflect on today") { ReviewJournal() }
                NavigationLink("Review failed workflows") { WorkflowRecoveryDesk() }
            }
        }
        .navigationTitle("Life review").pageIdentity("LifePulseDesk")
        .onReceive(NotificationCenter.default.publisher(for:ModelContext.didSave)) { note in
            if let source = note.object as? ModelContext,source.container === db.container { refresh += 1 }
        }
        .onReceive(NotificationCenter.default.publisher(for:.NSCalendarDayChanged)) { _ in refresh += 1 }
        .task(id:key) {
            guard phase == .active else { return }
            loaded = false
            error = ""
            do {
                try await Task.sleep(for:.milliseconds(180))
                results = try LifePulse.review(ModelContext(db.container),days:days,money:money,health:health)
                loaded = true
            } catch is CancellationError { return }
            catch { self.error = "Could not load the review. Your records were left in place." }
        }
    }
    private func trendSection(_ trend:LifePulse.Trend) -> some View {
        Section(trend.kind.rawValue) {
            Text(trend.description)
            if !trend.daily.isEmpty && days > 1 {
                Chart(trend.daily.keys.sorted(),id:\.self) { date in
                    BarMark(x:.value("Date",date,unit:.day),y:.value(trend.kind.money ? "USD" : trend.kind.rawValue,(trend.daily[date] ?? 0)/(trend.kind.money ? 100 : 1)))
                }.frame(height:105)
            }
            Text("\(trend.recordedDays) of \(days) days recorded").font(.caption)
            if trend.kind == .expense,let value = trend.current,let prior = trend.prior,value > prior {
                NavigationLink("Review the higher recorded spending") { DailyBook(category:"Expense") }
            } else if trend.kind.health {
                NavigationLink("Review targets") { HealthCoach() }
            }
        }
    }
}
