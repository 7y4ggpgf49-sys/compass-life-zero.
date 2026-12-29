import SwiftUI
import SwiftData
import Charts

private func cash(_ cents: Int) -> String {
    (Decimal(cents) / 100).formatted(.currency(code: "USD"))
}

private func amountUSD(_ text: String) -> Int? {
    if ["0", "0.0", "0.00", "0,0", "0,00"].contains(text) { return 0 }
    return BudgetMonth.limitCents(text)
}

private struct CashDay: Identifiable {
    let id: Date
    let deposit: Int
    let bills: Int
    let balance: Int
    let stressed: Int
    let adjusted: Int
}

private struct CashScenario {
    let rows: [CashDay]
    let charges: [(String, Date, Int)]
    let allowance: Int
    let reserve: Int
    let firstCheck: Date
    let missed: Int
    let purchase: Int
    var summary: String {
        let low = rows.min { $0.adjusted < $1.adjusted }
        let end = rows.last
        return [
            "90-day cash estimate • " + Date().formatted(),
            "Daily allowance before next payday " + (Calendar.current.isDateInToday(firstCheck) ? "Payday today" : cash(allowance)),
            "Protected cash " + cash(reserve),
            "Base ending cash " + cash(end?.balance ?? 0),
            "Skip first deposit (" + cash(missed) + ") • ending cash " + cash(end?.stressed ?? 0),
            "One-time cost " + cash(purchase) + " • ending cash " + cash(end?.adjusted ?? 0),
            "Lowest balance after purchase " + cash(low?.adjusted ?? 0),
            "Estimated from entered assumptions and unpaid bills. No bank reconciliation."
        ].joined(separator: "\n")
    }
}

struct CashPlanner: View {
    @Query(sort: \CompassBill.due) private var bills: [CompassBill]
    @Query(sort: \DailyRecord.created, order: .reverse) private var records: [DailyRecord]
    @Environment(\.modelContext) private var db
    @State private var opening = ""
    @State private var paycheck = ""
    @State private var cadence = 14
    @State private var payday = Calendar.current.date(byAdding: .day, value: 7, to: Date()) ?? Date()
    @State private var protected = "0"
    @State private var daily = "0"
    @State private var purchase = "0"
    @State private var purchaseDay = Date()
    @State private var selected: Date?
    @State private var message = ""
    private let cal = Calendar.current
    private var today: Date { cal.startOfDay(for: Date()) }
    private var end: Date { cal.date(byAdding: .day, value: 89, to: today) ?? today }

    var body: some View {
        CompassForm("CashPlanner",["90-day forecast • USD", "One-time purchase • separate scenario", "Saved estimates"]) {
            NavigationLink("Savings and recurring costs") { SavingScenarios() }
            Section("90-day forecast • USD") {
                TextField("Cash available now", text: $opening).guideField("Cash available now",empty:opening.isEmpty).keyboardType(.decimalPad)
                TextField("Take-home pay per deposit", text: $paycheck).guideField("Take-home pay per deposit",empty:paycheck.isEmpty).keyboardType(.decimalPad)
                DatePicker("Next payday", selection: $payday, in: today...end, displayedComponents: .date)
                Picker("Frequency", selection: $cadence) {
                    Text("Weekly").tag(7)
                    Text("Every two weeks").tag(14)
                    Text("Every four weeks").tag(28)
                }
                LabeledContent("Protected cash") { TextField("USD", text: $protected).guideField("USD",empty:protected.isEmpty).keyboardType(.decimalPad) }
                LabeledContent("Daily spending") { TextField("USD", text: $daily).guideField("USD",empty:daily.isEmpty).keyboardType(.decimalPad) }
                Text("Use a current balance including reserves, before the next deposit. Exclude bills from daily spending. Deposits post before same-day charges. Overdue bills count today.").font(.caption)
            }.id("90-day forecast • USD")
            Section("One-time purchase • separate scenario") {
                LabeledContent("Cost") { TextField("USD", text: $purchase).guideField("USD",empty:purchase.isEmpty).keyboardType(.decimalPad) }
                DatePicker("Purchase date", selection: $purchaseDay, in: today...end, displayedComponents: .date)
            }.id("One-time purchase • separate scenario")
            if let plan = forecast() {
                results(plan)
            } else {
                Text("Enter all amounts from zero to $10 million with up to two decimal places. Adjust dates to the next 90 days. Forecasts support up to 10,000 charges.")
            }
            Section("Saved estimates") {
                ForEach(records.filter { $0.category == "Cash estimate" }) { row in
                    DisclosureGroup(row.created.formatted()) {
                        Text(row.note).textSelection(.enabled)
                        ShareLink(item: row.note)
                    }
                }
            }.id("Saved estimates")
        }.pageIdentity("CashPlanner").navigationTitle("Cash planning").tint(Atlas.accent)
    }

    private func forecast() -> CashScenario? {
        guard var running = amountUSD(opening), let pay = amountUSD(paycheck),
              let floor = amountUSD(protected), let spend = amountUSD(daily), let cost = amountUSD(purchase),
              let offset = cal.dateComponents([.day], from: today, to: cal.startOfDay(for: payday)).day,
              (0..<90).contains(offset), purchaseDay >= today, cal.startOfDay(for: purchaseDay) <= end else { return nil }
        var charges: [(String, Date, Int)] = []
        var totals: [Date: Int] = [:]
        for bill in bills where !bill.paid {
            var due = cal.startOfDay(for: bill.due)
            while due <= end {
                guard charges.count < 10_000 else { return nil }
                charges.append((bill.title, due, bill.cents))
                totals[max(today, due), default: 0] += bill.cents
                guard let next = bill.nextDue(after: due), next > due else { break }
                due = cal.startOfDay(for: next)
            }
        }
        let before = totals.filter { $0.key < cal.startOfDay(for: payday) }.values.reduce(0, +)
        let allowance = offset == 0 ? 0 : max(0, running - floor - before) / offset
        var rows = [CashDay]()
        for index in 0..<90 {
            guard let day = cal.date(byAdding: .day, value: index, to: today) else { return nil }
            let income = index >= offset && (index - offset) % cadence == 0 ? pay : 0
            let due = totals[day] ?? 0
            running += income - due - spend
            rows.append(CashDay(id: day, deposit: income, bills: due, balance: running,
                                stressed: running - (index >= offset ? pay : 0),
                                adjusted: running - (day >= cal.startOfDay(for: purchaseDay) ? cost : 0)))
        }
        return CashScenario(rows: rows, charges: charges.sorted { $0.1 < $1.1 }, allowance: allowance,
                            reserve: floor, firstCheck: payday, missed: pay, purchase: cost)
    }

    @ViewBuilder private func results(_ plan: CashScenario) -> some View {
        Section("End-of-day balances") {
            if !cal.isDateInToday(plan.firstCheck) {
                LabeledContent("Daily ceiling until payday", value: cash(plan.allowance))
                Text("Replaces the daily spending assumption until payday. Excludes the optional purchase.").font(.caption)
            }
            Chart(plan.rows) { row in
                LineMark(x: .value("Day", row.id), y: .value("USD", Double(row.balance) / 100), series: .value("Case","Base")).foregroundStyle(Atlas.accent)
                LineMark(x: .value("Day", row.id), y: .value("USD", Double(row.stressed) / 100), series: .value("Case","Missed pay")).foregroundStyle(.orange)
                LineMark(x: .value("Day", row.id), y: .value("USD", Double(row.adjusted) / 100), series: .value("Case","Purchase")).foregroundStyle(.cyan)
            }.chartXSelection(value: $selected).frame(height: 185)
            if let row = plan.rows.first(where: { cal.isDate($0.id, inSameDayAs: selected ?? Date()) }) {
                Text(row.id.formatted(date: .abbreviated, time: .omitted)).fridayLens()
                LabeledContent("Deposits / bills", value: cash(row.deposit) + " / " + cash(row.bills))
                LabeledContent("Base", value: cash(row.balance)).foregroundStyle(Atlas.accent)
                LabeledContent("Miss first check", value: cash(row.stressed)).foregroundStyle(.orange)
                LabeledContent("With purchase", value: cash(row.adjusted)).foregroundStyle(.cyan)
            }
            breach("Base", plan, \.balance)
            breach("Miss first check", plan, \.stressed)
            breach("With purchase", plan, \.adjusted)
            DisclosureGroup("Projected charges • \(plan.charges.count)") {
                ForEach(plan.charges.indices, id: \.self) { index in
                    let item = plan.charges[index]
                    LabeledContent(item.0 + " · " + item.1.formatted(date: .abbreviated, time: .omitted), value: cash(item.2))
                }
            }
            Button("Save estimate to Daily log") {
                db.insert(DailyRecord("Cash estimate", plan.summary, 0))
                do { try db.save(); message = "Saved estimate." }
                catch { db.rollback(); message = error.localizedDescription }
            }
            if !message.isEmpty { Text(message) }
        }
    }

    private func breach(_ title: String, _ plan: CashScenario, _ key: KeyPath<CashDay, Int>) -> some View {
        let first = plan.rows.first { $0[keyPath: key] < plan.reserve }
        let low = plan.rows.map { $0[keyPath: key] }.min() ?? 0
        return VStack(alignment: .leading) {
            Text(title).font(.headline).fridayLens()
            if let first {
                Text("First below reserve on " + first.id.formatted(date: .abbreviated, time: .omitted) + " · peak gap " + cash(plan.reserve - low))
            } else { Text("Reserve maintained across 90 days.") }
        }
    }
}

private struct SavingScenarios: View {
    @Query private var bills: [CompassBill]
    @State private var goal = ""
    @State private var saved = "0"
    @State private var contribution = ""
    @State private var weeks = 12
    @State private var emergency = ""
    @State private var essential = ""
    @State private var months = 3
    @State private var cuts = Set<String>()

    var body: some View {
        CompassForm("SavingScenarios",["Sinking fund • USD", "Emergency runway", "Recurring costs to reconsider"]) {
            if let target = BudgetMonth.limitCents(goal),target > 0,let current = amountUSD(saved),current >= 0 {
                HStack {
                    Gauge(value:Double(min(target,current)),in:0...Double(target)) {
                        Text("Saved")
                    } currentValueLabel: { Text((Double(current)/Double(target)).formatted(.percent)) }
                        .gaugeStyle(.accessoryCircular)
                    VStack(alignment:.leading) {
                        Text("Left to set aside").font(.caption)
                        Text((Decimal(max(0,target-current))/100).formatted(.currency(code:"USD"))).font(.title2.monospacedDigit())
                    }
                }.padding().compassCard()
            }
            Section("Sinking fund • USD") {
                TextField("Future cost", text: $goal).guideField("Future cost",empty:goal.isEmpty).keyboardType(.decimalPad)
                LabeledContent("Already set aside") { TextField("USD", text: $saved).guideField("USD",empty:saved.isEmpty).keyboardType(.decimalPad) }
                TextField("Weekly deposit", text: $contribution).guideField("Weekly deposit",empty:contribution.isEmpty).keyboardType(.decimalPad)
                Stepper("Deadline in \(weeks) weeks", value: $weeks, in: 1...520)
                if let cost = BudgetMonth.limitCents(goal), let balance = amountUSD(saved), let add = amountUSD(contribution) {
                    let gap = max(0, cost - balance)
                    LabeledContent("Minimum weekly deposit", value: cash((gap + weeks - 1) / weeks))
                    LabeledContent("At deadline", value: cash(balance + add * weeks))
                    LabeledContent("Remaining shortfall", value: cash(max(0, gap - add * weeks)))
                    LabeledContent("If two deposits are missed", value: cash(balance + max(0, weeks - 2) * add))
                }
                Text("Assumes one deposit per week, no interest or withdrawals.").font(.caption)
            }.id("Sinking fund • USD")
            Section("Emergency runway") {
                TextField("Liquid emergency fund", text: $emergency).guideField("Liquid emergency fund",empty:emergency.isEmpty).keyboardType(.decimalPad)
                TextField("Monthly essential costs", text: $essential).guideField("Monthly essential costs",empty:essential.isEmpty).keyboardType(.decimalPad)
                Stepper("Target \(months) months", value: $months, in: 1...24)
                if let fund = amountUSD(emergency), let expense = BudgetMonth.limitCents(essential) {
                    LabeledContent("Months covered", value: (Double(fund) / Double(expense)).formatted(.number.precision(.fractionLength(2))))
                    LabeledContent("Amount still needed", value: cash(max(0, expense * months - fund)))
                }
            }.id("Emergency runway")
            Section("Recurring costs to reconsider") {
                let recurring = bills.filter { !$0.paid && ["weekly","biweekly","monthly"].contains($0.frequency) }
                if recurring.isEmpty { Text("No open recurring bills.") }
                ForEach(recurring) { bill in
                    Toggle(bill.title + " · " + cash(annual(bill)) + "/year", isOn: Binding(
                        get: { cuts.contains(bill.id) },
                        set: { on in if on { cuts.insert(bill.id) } else { cuts.remove(bill.id) } }))
                }
                let total = recurring.reduce(0) { $0 + annual($1) }
                let reduction = recurring.filter { cuts.contains($0.id) }.reduce(0) { $0 + annual($1) }
                LabeledContent("Current annualized", value: cash(total))
                LabeledContent("After selected cuts", value: cash(total - reduction))
                LabeledContent("Monthly savings estimate", value: cash((reduction + 6) / 12))
                Text("Assumes 52 weekly, 26 biweekly or 12 monthly charges per series. Selection does not cancel bills.").font(.caption)
            }.id("Recurring costs to reconsider")
        }.pageIdentity("SavingScenarios").navigationTitle("Savings scenarios").tint(Atlas.accent)
    }

    private func annual(_ bill: CompassBill) -> Int {
        bill.cents * (bill.frequency == "weekly" ? 52 : bill.frequency == "biweekly" ? 26 : 12)
    }
}
