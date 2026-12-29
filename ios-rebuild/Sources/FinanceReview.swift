import SwiftUI
import SwiftData
import Charts

let dashboardAccent = Atlas.accent

private func financeUSD(_ cents: Int) -> String {
    (Decimal(cents) / 100).formatted(.currency(code: "USD"))
}

struct FinanceReview: View {
    @Query(filter: #Predicate<DailyRecord> { $0.category == "Income" || $0.category == "Expense" },
           sort: \DailyRecord.created) private var rows: [DailyRecord]
    private let calendar = Calendar.current

    private struct Week: Identifiable {
        let id: Date
        let income, outflow, days: Int
    }

    private var baseline: [Week] {
        let today = calendar.startOfDay(for: .now)
        return (0..<4).compactMap { n in
            guard let start = calendar.date(byAdding: .day, value: n*7-28, to: today),
                  let end = calendar.date(byAdding: .day, value: 7, to: start) else { return nil }
            let records = rows.filter { $0.created >= start && $0.created < end }
            let income = records.filter { $0.category == "Income" }.reduce(0) { $0 + $1.amount }
            let outflow = records.filter { $0.category == "Expense" }.reduce(0) { $0 + $1.amount }
            let days = Set(records.map { calendar.startOfDay(for: $0.created) }).count
            return Week(id: start, income: income, outflow: outflow, days: days)
        }
    }

    private var recurring: [String] {
        let now = Date()
        guard let start = calendar.date(byAdding: .day, value: -120, to: now) else { return [] }
        var groups: [String: [DailyRecord]] = [:]
        for row in rows where row.category == "Expense" && row.created >= start && row.created <= now {
            let name = row.note.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !name.isEmpty, name.count <= 100 else { continue }
            groups[name, default: []].append(row)
        }
        var matches = [String]()
        for name in groups.keys.sorted() {
            guard let group = groups[name], group.count >= 3 else { continue }
            let avg = (group.reduce(0) { $0 + $1.amount } + group.count/2) / group.count
            guard group.allSatisfy({ abs($0.amount-avg) <= max(100, avg/20) }) else { continue }
            let days = group.map { calendar.startOfDay(for: $0.created) }
            let gaps = zip(days,days.dropFirst()).map { a,b in calendar.dateComponents([.day], from: a, to: b).day ?? 0 }
            let weekly = gaps.allSatisfy { (6...8).contains($0) }
            guard weekly || gaps.allSatisfy({ (27...33).contains($0) }) else { continue }
            let cycle = weekly ? "weekly" : "monthly"
            matches.append("\(name) • \(financeUSD(avg)) \(cycle) • \(group.count) entries")
            if matches.count == 20 { break }
        }
        return matches
    }

    @State private var showWeeks = false
    @State private var weeklyMetric = "Net"
    private func amount(_ week: Week) -> Int {
        switch weeklyMetric {
        case "Income": return week.income
        case "Expenses": return week.outflow
        default: return week.income - week.outflow
        }
    }

    private func overview(_ weeks: [Week]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Weekly measure", selection: $weeklyMetric) {
                ForEach(["Net", "Income", "Expenses"], id: \.self) { Text($0) }
            }.pickerStyle(.segmented)
            if let latest = weeks.last, latest.days > 0 {
                Text(financeUSD(amount(latest))).font(.largeTitle.bold()).monospacedDigit().foregroundStyle(dashboardAccent)
                Text("7 days through yesterday • \(latest.days) days logged").font(.caption)
                if let prior = weeks.dropLast().last, prior.days > 0 {
                    let delta = amount(latest) - amount(prior)
                    Label(financeUSD(abs(delta)) + (delta == 0 ? " change" : delta > 0 ? " higher" : " lower") + " vs prior week",
                          systemImage: delta == 0 ? "minus" : delta > 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.subheadline)
                }
            } else { Text("No entries in the last completed seven days.") }
            if weeks.contains(where: { $0.days > 0 }) {
                Chart(weeks) { week in
                    if week.days > 0 {
                        BarMark(x: .value("Starting", week.id.formatted(.dateTime.month(.abbreviated).day())),
                                y: .value("USD", Double(amount(week)) / 100))
                        .foregroundStyle(amount(week) < 0 ? Color.orange : dashboardAccent)
                        .cornerRadius(5)
                    }
                }.frame(height: 108)
            }
        }.padding(.vertical, 8)
    }

    var body: some View {
        let weeks = baseline
        let matches = recurring
        CompassList("FinanceReview",["Recorded income • 28 days through yesterday", "Possible recurring expenses"]) {
            NavigationLink("7 or 30 day cash flow") { CashWindow() }
            overview(weeks).listRowBackground(CompassPane().fridayLens())
            NavigationLink("Payday forecast and savings scenarios") { CashPlanner() }
            NavigationLink("Monthly budget") { MonthlyBudget() }
            NavigationLink("Compare debt payoff strategies") { DebtComparison() }
            NavigationLink("Set bill reminders") { BillReview() }
            Section("Recorded income • 28 days through yesterday") {
                DisclosureGroup("Weekly breakdown", isExpanded: $showWeeks) {
                    ForEach(weeks) { week in
                        VStack(alignment: .leading) {
                            Text("Week of " + week.id.formatted(date: .abbreviated, time: .omitted)).bold()
                            Text("\(financeUSD(week.income)) in • \(financeUSD(week.outflow)) out")
                            Text("\(week.days)/7 days with records").font(.caption)
                        }
                    }
                }
                if weeks.count == 4 {
                    LabeledContent("Average weekly income", value: financeUSD((weeks.reduce(0) { $0 + $1.income } + 2)/4))
                    LabeledContent("Average weekly outflow", value: financeUSD((weeks.reduce(0) { $0 + $1.outflow } + 2)/4))
                }
                Text("Missing days count as zero. Actual income and spending may differ.").font(.caption)
            }.id("Recorded income • 28 days through yesterday")
            Section("Possible recurring expenses") {
                Text("Three or more similar amounts with matching notes and weekly or monthly spacing in the last 120 days. Verify before treating these as bills.").font(.caption)
                if matches.isEmpty { Text("No matching patterns.") }
                ForEach(matches, id: \.self) { Text($0) }
            }.id("Possible recurring expenses")
        }.tint(dashboardAccent).pageIdentity("FinanceReview").navigationTitle("Finance review")
    }
}

private struct DebtComparison: View {
    struct Debt: Identifiable {
        let id = UUID()
        let name: String
        var balance: Int
        let rate, minimum: Int
    }
    @State private var debts = [Debt]()
    @State private var name = ""
    @State private var balance = ""
    @State private var apr = ""
    @State private var minimum = ""
    @State private var extra = "0"
    @State private var message = ""

    var body: some View {
        CompassForm("DebtComparison",["Scenario • temporary", "Fixed monthly budget"]) {
            if !debts.isEmpty {
                let total = debts.reduce(0.0) { $0 + Double($1.balance) }
                Section("Share of balance") {
                    ForEach(debts.sorted { $0.balance > $1.balance }) { debt in
                        let ratio = Double(debt.balance)/max(1,total)
                        ProgressView(value:ratio) { Text(debt.name) } currentValueLabel: { Text(ratio.formatted(.percent)) }
                    }
                }
            }
            Section("Scenario • temporary") {
                TextField("Debt name", text: $name).guideField("Debt name",empty:name.isEmpty)
                TextField("Balance USD", text: $balance).guideField("Balance USD",empty:balance.isEmpty).keyboardType(.decimalPad)
                TextField("APR %", text: $apr).guideField("APR %",empty:apr.isEmpty).keyboardType(.decimalPad)
                TextField("Monthly minimum USD", text: $minimum).guideField("Monthly minimum USD",empty:minimum.isEmpty).keyboardType(.decimalPad)
                Button("Add debt") { add() }.disabled(debts.count >= 20)
            }.id("Scenario • temporary")
            Section("Fixed monthly budget") {
                ForEach(debts) { debt in
                    Text("\(debt.name) • \(financeUSD(debt.balance)) • \(Double(debt.rate)/100)% • \(financeUSD(debt.minimum)) minimum")
                }.onDelete { debts.remove(atOffsets: $0); message = "" }
                TextField("Extra per month USD", text: $extra).guideField("Extra per month USD",empty:extra.isEmpty).keyboardType(.decimalPad)
                    .onChange(of: extra) { _,_ in message = "" }
                Button("Compare strategies") {
                    guard let additional = extra == "0" ? 0 : BudgetMonth.limitCents(extra) else {
                        message = "Enter zero or a positive extra payment."; return
                    }
                    let budget = debts.reduce(additional) { $0 + $1.minimum }
                    message = "Monthly budget " + financeUSD(budget)
                    message += "\nAvalanche • highest rate first\n" + simulate(budget, avalanche: true)
                    message += "\nSnowball • smallest balance first\n" + simulate(budget, avalanche: false)
                }.disabled(debts.isEmpty)
                Text("Fixed APR and monthly interest. No fees or new charges. Unused payments roll into the next debt.").font(.caption)
                if !message.isEmpty { Text(message).textSelection(.enabled) }
            }.id("Fixed monthly budget")
        }.pageIdentity("DebtComparison").navigationTitle("Debt comparison")
    }

    private func add() {
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty, let amount = BudgetMonth.limitCents(balance),
              let rate = apr == "0" ? 0 : BudgetMonth.limitCents(apr), rate <= 10_000,
              let payment = BudgetMonth.limitCents(minimum) else {
            message = "Check the name, positive USD amounts and APR from 0 to 100."; return
        }
        debts.append(Debt(name: title, balance: amount, rate: rate, minimum: payment))
        name = ""; balance = ""; apr = ""; minimum = ""; message = ""
    }

    private func simulate(_ budget: Int, avalanche: Bool) -> String {
        var items = debts
        var interest = 0
        var order = [String]()
        for month in 1...600 {
            var available = budget
            for i in items.indices where items[i].balance > 0 {
                let charge = (items[i].balance * items[i].rate + 60_000) / 120_000
                items[i].balance += charge
                interest += charge
                let payment = min(items[i].balance, items[i].minimum)
                items[i].balance -= payment
                available -= payment
                if items[i].balance == 0 { order.append(items[i].name) }
            }
            let priority = items.indices.sorted { a,b in
                let x = items[a], y = items[b]
                if avalanche && x.rate != y.rate { return x.rate > y.rate }
                if x.balance != y.balance { return x.balance < y.balance }
                return x.rate > y.rate
            }
            for i in priority where available > 0 && items[i].balance > 0 {
                let payment = min(items[i].balance, available)
                items[i].balance -= payment
                available -= payment
                if items[i].balance == 0 { order.append(items[i].name) }
            }
            if items.allSatisfy({ $0.balance == 0 }) {
                return "\(month) months • \(financeUSD(interest)) interest\n" + order.joined(separator: " → ")
            }
            if items.contains(where: { $0.balance > 10_000_000_000_000 }) { break }
        }
        return "No payoff within model limits (600 months or balance cap)."
    }
}

private struct BillReview: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @State private var title = ""
    @State private var due = Date().addingTimeInterval(86400)
    @State private var lead = 0
    @State private var status = ""
    private var reminder: Date {
        Calendar.current.date(byAdding: .day, value: -lead, to: due) ?? due
    }
    private var label: String {
        "Bill due: " + title.trimmingCharacters(in: .whitespacesAndNewlines) + " • " + due.formatted(date: .numeric, time: .omitted)
    }
    var body: some View {
        CompassForm("BillReview",["New bill", "Open bill tasks"]) {
            Section("New bill") {
                TextField("Bill name", text: $title).guideField("Bill name",empty:title.isEmpty)
                DatePicker("Due", selection: $due, in: Date.now...)
                Stepper("Remind \(lead) days before", value: $lead, in: 0...14)
                VStack(alignment:.leading,spacing:8) {
                    Label(reminder.formatted(),systemImage:"checklist")
                    Text("\(lead) days until payment").font(.caption)
                    Label(due.formatted(),systemImage:"calendar.badge.clock")
                }.padding().compassCard().fridayLens(.deadline)
                Text("Appears in Tasks. No payment or push notification is sent.").font(.caption)
                Button("Save bill task") {
                    guard reminder > Date() else { status = "Choose a future reminder."; return }
                    guard !tasks.contains(where: { $0.title.localizedCaseInsensitiveCompare(label) == .orderedSame }) else {
                        status = "This bill is already recorded."; return
                    }
                    context.insert(CompassTask(title: label, dueDate: reminder))
                    do { try context.save(); title = ""; status = "Saved to Tasks." }
                    catch { context.rollback(); status = error.localizedDescription }
                }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                if !status.isEmpty { Text(status) }
            }.id("New bill")
            Section("Open bill tasks") {
                ForEach(tasks.filter { !$0.isComplete && $0.title.hasPrefix("Bill due: ") }) { task in
                    VStack(alignment: .leading) {
                        Text(task.title)
                        Text(task.dueDate.formatted()).font(.caption)
                        Button("Mark task complete") {
                            task.isComplete = true
                            task.updatedAt = Date()
                            do { try context.save() }
                            catch { context.rollback(); status = error.localizedDescription }
                        }
                    }
                }
            }.id("Open bill tasks")
        }.pageIdentity("BillReview").navigationTitle("Bill reminders")
    }
}
