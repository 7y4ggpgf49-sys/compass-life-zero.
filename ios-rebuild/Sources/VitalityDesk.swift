import SwiftUI
import SwiftData

struct VitalityDesk: View {
    var body: some View {
        CompassList("VitalityDesk",["Coaching", "Money", "Health and training", "Mind and habits", "Records"]) {
            Section("Coaching") {
                NavigationLink { VitalCoach() } label: { Label("Progress coach and alerts",systemImage:"target") }
                NavigationLink("Behavior patterns") { VitalPatterns() }
                NavigationLink("Spending review") { VitalSignals() }
            }.id("Coaching")
            Section("Money") {
                NavigationLink { VitalBudget() } label: { Label("Spending and subscriptions",systemImage:"creditcard") }
                NavigationLink { VitalGoals() } label: { Label("Savings, trips and splits",systemImage:"person.2") }
                NavigationLink { VitalLedger() } label: { Label("Chime, banks and spreadsheets",systemImage:"tablecells") }
            }.id("Money")
            Section("Health and training") {
                NavigationLink { VitalMeals() } label: { Label("Meals and groceries",systemImage:"basket") }
                NavigationLink { VitalTraining() } label: { Label("Project 365 and strength",systemImage:"dumbbell") }
                NavigationLink("Health goals and boxing") { HealthCoach() }
                NavigationLink("Build a training week") { TrainingReview() }
            }.id("Health and training")
            Section("Mind and habits") {
                NavigationLink { VitalMind() } label: { Label("Mood and sleep patterns",systemImage:"moon.stars") }
                NavigationLink { VitalPause() } label: { Label("Breathing and grounding",systemImage:"wind") }
                NavigationLink { VitalHabits() } label: { Label("Habit costs and triggers",systemImage:"repeat") }
                NavigationLink("Habit streaks and goals") { ProgressDesk() }
            }.id("Mind and habits")
            Section("Records") {
                NavigationLink("Daily log and history") { DailyBook() }
                Text("Saved entries appear in Daily log and encrypted backups. Check sync preferences before recording sensitive information.").font(.footnote)
            }.id("Records")
        }.pageIdentity("VitalityDesk").navigationTitle("Life tracker").tint(Atlas.accent)
    }
}

enum Vital {
    static func usd(_ cents: Int) -> String { (Decimal(cents)/100).formatted(.currency(code:"USD")) }

    static func start(_ days: Int, now:Date = .now) -> Date {
        let cal = Calendar.current
        return cal.date(byAdding:.day,value:1-days,to:cal.startOfDay(for:now)) ?? now
    }

    static func clean(_ string:String) -> String { string.trimmingCharacters(in:.whitespacesAndNewlines) }

    static func amount(_ input:String) -> Int? {
        clean(input).isEmpty || clean(input) == "0" ? 0 : BudgetMonth.limitCents(input)
    }

    static func save(_ db: ModelContext, _ rows: [DailyRecord] = [], status: inout String) -> Bool {
        for row in rows { db.insert(row) }
        do { try db.save(); status = "Saved."; return true }
        catch { db.rollback(); status = error.localizedDescription; return false }
    }

    static func tagged(_ kind:String,_ note:String,_ amount:Int,_ tags:[String]) -> DailyRecord {
        let row = DailyRecord(kind,note,amount)
        row.documentTags = tags
        return row
    }

    static func total(_ rows:[DailyRecord], _ kind:String, from:Date = .distantPast) -> Int {
        rows.filter { $0.category == kind && $0.created >= from && $0.created <= Date.now }.reduce(0) { $0 + $1.amount }
    }

    static func decimal(_ n:Double) -> String { n.formatted(.number.precision(.fractionLength(0...1))) }
}

struct VitalMoneyField: View {
    let name:String
    @Binding var input:String
    init(_ name:String,_ input:Binding<String>) { self.name = name; _input = input }
    var body: some View {
        TextField(name + " (USD)",text:$input).keyboardType(.decimalPad).accessibilityLabel(name + " in dollars")
    }
}
