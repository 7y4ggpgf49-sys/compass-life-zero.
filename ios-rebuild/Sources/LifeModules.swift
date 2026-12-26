import SwiftUI
import SwiftData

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
        List {
            NavigationLink("Weekly insights and daily alerts") { WeeklyInsights() }
            NavigationLink("Mood, energy and stress") { MoodEntry() }
            ForEach(Self.categories.values.sorted().filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }, id: \.self) { category in
                NavigationLink(category) { DailyBook(category: category) }
            }
        }.searchable(text: $query).navigationTitle("Life systems")
    }
}

private struct MoodEntry: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var mood = 7
    @State private var stress = 5
    @State private var energy = 5
    @State private var focus = ""
    @State private var error = ""
    var body: some View {
        Form {
            Stepper("Mood · \(mood)/10",value: $mood,in: 1...10)
            Stepper("Stress · \(stress)/10",value: $stress,in: 0...10)
            Stepper("Energy · \(energy)/10",value: $energy,in: 0...10)
            TextField("What matters right now?",text: $focus,axis: .vertical)
            Button("Save check-in") {
                let db = ModelContext(context.container)
                db.insert(DailyRecord("Mood (1–10)", "Stress \(stress) · Energy \(energy) · " + focus, mood))
                do { try db.save(); dismiss() } catch { self.error = error.localizedDescription }
            }
            Text(error)
        }.navigationTitle("Daily check-in")
    }
}

struct WeeklyInsights: View {
    @Query private var rows: [DailyRecord]
    @Query private var tasks: [CompassTask]
    @Query private var bills: [CompassBill]
    @AppStorage("daily.water") private var water = 0
    @AppStorage("daily.protein") private var protein = 0
    private let metrics = ["Water (oz)","Protein (g)","Calories","Training (min)","Sleep (min)","Smoking (sessions)","Learning (min)","Work (min)"]
    var body: some View {
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let week = calendar.date(byAdding: .day,value: -6,to: today) ?? today
        let previous = calendar.date(byAdding: .day,value: -7,to: week) ?? week
        let recent = rows.filter { $0.created >= previous && $0.created <= now }
        List {
            Section("Today's alerts") {
                LabeledContent("Overdue tasks",value: String(tasks.filter { !$0.isComplete && $0.dueDate < now }.count))
                ForEach(bills.filter { !$0.paid && $0.due <= now || !$0.paid && calendar.isDateInToday($0.due) }) { bill in
                    Text(bill.title + " · due " + bill.due.formatted(date: .abbreviated,time: .omitted))
                }
                NavigationLink("Review bills") { BillDesk() }
                NavigationLink("Set a reminder") { NativeReminderScreen() }
            }
            Section("Your daily targets • zero disables") {
                Stepper("Water · \(water) oz",value: $water,in: 0...500,step: 4)
                Stepper("Protein · \(protein) g",value: $protein,in: 0...500,step: 5)
                ForEach(metrics.prefix(2),id: \.self) { metric in
                    let target = metric == metrics[0] ? water : protein
                    let sum = recent.filter { $0.created >= today && $0.category == metric }.reduce(0) { $0 + $1.amount }
                    if target > 0 { ProgressView(metric + " · \(sum) logged",value: Double(min(target,max(0,sum))),total: Double(target)) }
                }
            }
            Section("Recorded totals • this week / prior week") {
                Text("Seven days including today, compared with the preceding seven. A dash means no entries.").font(.caption)
                ForEach(metrics,id: \.self) { metric in
                    let matches = recent.filter { $0.category == metric }
                    LabeledContent(metric, value: total(matches.filter { $0.created >= week }) + " / " + total(matches.filter { $0.created < week }))
                }
            }
        }.navigationTitle("Insights")
    }
    private func total(_ values: [DailyRecord]) -> String {
        values.isEmpty ? "—" : String(values.reduce(0) { $0 + $1.amount })
    }
}
