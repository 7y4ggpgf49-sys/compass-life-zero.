import SwiftUI
import SwiftData
import Charts

struct MoneyHistory: View {
    @Environment(\.modelContext) private var db
    @Query(sort: \DailyRecord.created) private var rows: [DailyRecord]
    @State private var phrase = ""
    @State private var cap = ""
    @State private var assets = ""
    @State private var debts = ""
    @State private var date = Date()
    @State private var month = Date()
    @State private var error = ""
    @State private var selection: Date?

    private func usd(_ cents: Int) -> String {
        (Decimal(cents)/100).formatted(.currency(code:"USD"))
    }
    private var keyword: String { phrase.trimmingCharacters(in:.whitespacesAndNewlines) }
    private var limits: [DailyRecord] {
        rows.filter { $0.category == "Category limit" && !$0.note.isEmpty && $0.amount > 0 }
            .sorted { $0.note.count > $1.note.count || ($0.note.count == $1.note.count && $0.note < $1.note) }
    }
    private var balances: [DailyRecord] { rows.filter { $0.category == "Net worth" } }
    private func save() {
        do { try db.save(); error = "" }
        catch { db.rollback(); self.error = error.localizedDescription }
    }
    private func addLimit() {
        guard let amount = BudgetMonth.limitCents(cap), (1...60).contains(keyword.count) else {
            error = "Enter a keyword up to 60 characters and a positive dollar amount."; return
        }
        if let old = limits.first(where:{ $0.note.localizedCaseInsensitiveCompare(keyword) == .orderedSame }) {
            old.amount = amount
        } else { db.insert(DailyRecord("Category limit", keyword, amount)) }
        save()
        if error.isEmpty { phrase = ""; cap = "" }
    }
    private func addBalance() {
        func cents(_ text: String) -> Int? {
            ["0","0.0","0.00"].contains(text) ? 0 : BudgetMonth.limitCents(text)
        }
        guard let a = cents(assets), let d = cents(debts) else {
            error = "Enter both totals in dollars, including zero. Each total can be up to $10 million."; return
        }
        let row = DailyRecord("Net worth","Assets \(usd(a)) • Debts \(usd(d))",a-d)
        row.created = date
        db.insert(row)
        save()
        if error.isEmpty { assets = ""; debts = "" }
    }
    private var breakdown: some View {
        let rules = limits
        let expenses = rows.filter { $0.category == "Expense" && Calendar.current.isDate($0.created,equalTo:month,toGranularity:.month) }
        let groups = Dictionary(grouping: expenses) { expense in
            rules.first { expense.note.localizedCaseInsensitiveContains($0.note) }?.note ?? ""
        }
        return Section("Monthly spending") {
            DatePicker("Month containing",selection:$month,in:...Date.now,displayedComponents:.date)
            ForEach(rules) { rule in
                let entries = groups[rule.note] ?? []
                let sum = entries.reduce(0) { $0 + $1.amount }
                DisclosureGroup {
                    ForEach(entries) { row in LabeledContent(row.note,value:usd(row.amount)) }
                    Button("Remove limit",role:.destructive) { db.delete(rule); save() }
                } label: {
                    VStack(alignment:.leading) {
                        Text(rule.note)
                        ProgressView(value:min(1,max(0,Double(sum)/Double(rule.amount))))
                            .tint(sum > rule.amount ? Color.red : dashboardAccent)
                        Text(usd(sum) + " of " + usd(rule.amount)).font(.caption)
                    }
                }
            }
            let rest = groups[""] ?? []
            DisclosureGroup("Uncategorized · " + usd(rest.reduce(0) { $0 + $1.amount })) {
                ForEach(rest) { row in LabeledContent(row.note.isEmpty ? "Expense" : row.note,value:usd(row.amount)) }
            }
        }
    }
    private var history: some View {
        let points = balances
        return Section("Net worth history") {
            if let last = points.last {
                Text(usd(last.amount)).font(.largeTitle.bold()).foregroundStyle(dashboardAccent)
                Chart(points) { row in
                    LineMark(x:.value("Date",row.created),y:.value("USD",Double(row.amount)/100))
                    PointMark(x:.value("Date",row.created),y:.value("USD",Double(row.amount)/100))
                }.foregroundStyle(dashboardAccent).chartXSelection(value:$selection).frame(height:160)
                if let selection, let nearest = points.min(by:{
                    abs($0.created.timeIntervalSince(selection)) < abs($1.created.timeIntervalSince(selection))
                }) {
                    LabeledContent(nearest.created.formatted(),value:usd(nearest.amount))
                }
                ForEach(points.reversed()) { row in
                    DisclosureGroup(row.created.formatted() + " · " + usd(row.amount)) {
                        Text(row.note)
                        Button("Remove snapshot",role:.destructive) { db.delete(row); save() }
                    }
                }
            } else { Text("Record your first snapshot below.") }
        }
    }
    var body: some View {
        CompassForm("MoneyHistory",["Monthly limits", "Personal balance sheet"]) {
            Section("Monthly limits") {
                Text("Group Daily log expenses by a word in the description. The longest match wins. Rules apply to every month. Reuse a keyword to change its limit.")
                TextField("Keyword, e.g. Travel",text:$phrase)
                TextField("Monthly USD",text:$cap).guideField("Monthly USD",empty:cap.isEmpty).keyboardType(.decimalPad)
                Button("Save limit",action:addLimit)
            }.id("Monthly limits")
            breakdown
            history
            Section("Personal balance sheet") {
                DatePicker("As of",selection:$date,in:...Date.now)
                TextField("Total assets in USD",text:$assets).guideField("Total assets in USD",empty:assets.isEmpty).keyboardType(.decimalPad)
                TextField("Total debt in USD",text:$debts).guideField("Total debt in USD",empty:debts.isEmpty).keyboardType(.decimalPad)
                Button("Record snapshot",action:addBalance)
            }.id("Personal balance sheet")
        }.pageIdentity("MoneyHistory").navigationTitle("Money history").scrollDismissesKeyboard(.interactively)
            .alert("Check entry",isPresented:Binding(get:{ !error.isEmpty },set:{ if !$0 { error = "" } })) {
                Button("OK") { error = "" }
            } message: { Text(error) }
    }
}
