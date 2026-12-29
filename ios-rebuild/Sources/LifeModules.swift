import SwiftUI
import SwiftData
import Charts

struct LifeModules: View {
    static let categories = [
        "water":"Water (oz)", "smoke":"Smoking (sessions)", "meal":"Protein (g)",
        "expense":"Expense", "income":"Income", "mood":"Mood (1–10)", "sleep":"Sleep (min)",
        "workout":"Training (min)", "caffeine":"Caffeine (servings)", "alcohol":"Alcohol (servings)",
        "supplement":"Supplements (servings)", "work":"Work (min)", "journal":"Journal", "faith":"Faith",
        "learning":"Learning (min)", "relationship":"Relationships", "vehicle":"Vehicle", "grooming":"Grooming",
        "project":"Projects", "knowledge":"Knowledge", "inventory":"Inventory", "travel":"Travel",
        "decision":"Decisions", "emergency":"Emergency plan", "health":"Health notes", "housing":"Housing"
    ]
    @State private var query = ""
    var body: some View {
        CompassList {
            if query.isEmpty {
                NavigationLink("Health and coaching") { HealthCoach() }
            NavigationLink("Growth and achievements") { GrowthDesk() }
            NavigationLink("Practice, faith and learning") { PracticeDesk() }
            NavigationLink("Projects and photography") { ProjectDesk() }
            NavigationLink("Goals and milestones") { GoalDesk() }
            NavigationLink { WeeklyInsights() } label: {
                Label("Weekly insights and daily alerts", systemImage: "chart.xyaxis.line")
                    .font(.headline).foregroundStyle(dashboardAccent).padding(.vertical, 10)
            }.listRowBackground(CompassPane().fridayLens())
            NavigationLink("Mood, energy and stress") { MoodEntry() }
            }
            let matches = Self.categories.values.sorted().filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }
            if matches.isEmpty { ContentUnavailableView.search(text:query) }
            ForEach(matches, id: \.self) { category in
                NavigationLink(category) { DailyBook(category: category) }
            }
        }.searchable(text: $query).pageIdentity("LifeModules").navigationTitle("Life systems")
    }
}

struct MoodEntry: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var mood = 7
    @State private var stress = 5
    @State private var energy = 5
    @State private var focus = ""
    @State private var error = ""
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
            Label(Date.now.formatted(date:.complete,time:.omitted),systemImage:"sun.horizon")
            HStack {
                meter("Mood",$mood,1,.blue)
                meter("Stress",$stress,0,.orange)
                meter("Energy",$energy,0,.mint)
            }.padding(.vertical).compassCard()
            Text("Today’s focus").font(.headline)
            TextField("What matters right now?",text: $focus,axis: .vertical)
            Button("Save check-in") {
                let db = ModelContext(context.container)
                db.insert(DailyRecord("Mood (1–10)", "Stress \(stress) · Energy \(energy) · " + focus, mood))
                do { try db.save(); dismiss() } catch { self.error = error.localizedDescription }
            }
            .compassAction()
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            }.padding()
        }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
        .pageIdentity("MoodEntry").navigationTitle("Daily check-in")
    }
    private func meter(_ label:String,_ value:Binding<Int>,_ minimum:Int,_ color:Color) -> some View {
        VStack {
            Gauge(value:Double(value.wrappedValue),in:0...10) {
                Text(label)
            } currentValueLabel: { Text(String(value.wrappedValue)) }
            .gaugeStyle(.accessoryCircular).tint(color)
            Text(label).font(.caption)
            Stepper(label,value:value,in:minimum...10).labelsHidden().accessibilityValue(String(value.wrappedValue))
        }.frame(maxWidth:.infinity)
    }
}

struct WeeklyInsights: View {
    @Query private var rows: [DailyRecord]
    @Query private var tasks: [CompassTask]
    @Query private var bills: [CompassBill]
    @AppStorage("daily.water") private var water = 0
    @AppStorage("daily.protein") private var protein = 0
    @AppStorage("compass.weekly.feature") private var feature = "Water (oz)"

    private func comparison(_ recent: [DailyRecord], week: Date) -> some View {
        let calendar = Calendar.current
        let log = recent.filter { $0.category == feature }
        let grouped = Dictionary(grouping: log) { calendar.startOfDay(for: $0.created) }
        let days = grouped.keys.sorted()
        let current = log.filter { $0.created >= week }
        let prior = log.filter { $0.created < week }
        return VStack(alignment: .leading, spacing: 10) {
            Picker("Track", selection: $feature) {
                ForEach(metrics, id: \.self) { Text($0) }
            }.tint(dashboardAccent)
            HStack {
                VStack(alignment: .leading) {
                    Text("Last 7 days").font(.caption).fridayLens()
                    Text(total(current)).font(.title.bold()).foregroundStyle(dashboardAccent).fridayLens()
                }
                Spacer()
                VStack(alignment: .trailing) {
                    Text("Prior 7 days").font(.caption).fridayLens()
                    Text(total(prior)).font(.title2.weight(.medium)).fridayLens()
                }
            }.monospacedDigit()
            if !days.isEmpty {
                Chart(days, id: \.self) { day in
                    let sum = (grouped[day] ?? []).reduce(0) { $0 + $1.amount }
                    BarMark(x: .value("Day", day, unit: .day), y: .value(feature, sum))
                        .foregroundStyle(day < week ? Color.gray : dashboardAccent)
                        .cornerRadius(3)
                }.frame(height: 110)
                Text("\(days.count) of 14 days logged • missing days are unknown.").font(.caption).fridayLens()
            } else { Text("No entries in the last 14 days.").font(.caption) }
            NavigationLink("Log \(feature)") { DailyBook(category: feature) }
        }.padding(.vertical, 8)
    }

    private let metrics = ["Water (oz)","Protein (g)","Calories","Training (min)","Sleep (min)","Smoking (sessions)","Learning (min)","Work (min)"]
    var body: some View {
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let week = calendar.date(byAdding: .day,value: -6,to: today) ?? today
        let previous = calendar.date(byAdding: .day,value: -7,to: week) ?? week
        let recent = rows.filter { $0.created >= previous && $0.created <= now }
        CompassList("WeeklyInsights",["Today's alerts", "Your daily targets • zero disables", "Recorded totals • this week / prior week"]) {
            comparison(recent, week: week).listRowBackground(CompassPane().fridayLens())
            Section("Today's alerts") {
                LabeledContent("Overdue tasks",value: String(tasks.filter { !$0.isComplete && $0.dueDate < now }.count))
                ForEach(bills.filter { !$0.paid && $0.due <= now || !$0.paid && calendar.isDateInToday($0.due) }) { bill in
                    Text(bill.title + " · due " + bill.due.formatted(date: .abbreviated,time: .omitted))
                }
                NavigationLink("Review bills") { BillDesk() }
                NavigationLink("Set a reminder") { NativeReminderScreen() }
            }.id("Today's alerts")
            Section("Your daily targets • zero disables") {
                Stepper("Water · \(water) oz",value: $water,in: 0...500,step: 4)
                Stepper("Protein · \(protein) g",value: $protein,in: 0...500,step: 5)
                ForEach(metrics.prefix(2),id: \.self) { metric in
                    let target = metric == metrics[0] ? water : protein
                    let sum = recent.filter { $0.created >= today && $0.category == metric }.reduce(0) { $0 + $1.amount }
                    if target > 0 { ProgressView(metric + " · \(sum) logged",value: Double(min(target,max(0,sum))),total: Double(target)) }
                }
            }.id("Your daily targets • zero disables")
            Section("Recorded totals • this week / prior week") {
                Text("Seven days including today, compared with the preceding seven. A dash means no entries.").font(.caption)
                ForEach(metrics,id: \.self) { metric in
                    let matches = recent.filter { $0.category == metric }
                    LabeledContent(metric, value: total(matches.filter { $0.created >= week }) + " / " + total(matches.filter { $0.created < week }))
                }
            }.id("Recorded totals • this week / prior week")
        }.tint(dashboardAccent).pageIdentity("WeeklyInsights").navigationTitle("Insights")
    }
    private func total(_ values: [DailyRecord]) -> String {
        values.isEmpty ? "—" : String(values.reduce(0) { $0 + $1.amount })
    }
}
