import SwiftUI
import SwiftData
import Charts

struct MonthlyBudget: View {
    @Query(filter: #Predicate<DailyRecord> { $0.category == "Expense" || $0.category == "Income" })
    private var rows: [DailyRecord]
    @AppStorage("compass.monthlyBudgetCents") private var limit = 0
    @State private var input = ""
    @State private var error = ""
    @State private var now = Date()
    @Environment(\.scenePhase) private var phase

    private func usd(_ cents: Int) -> String {
        (Decimal(cents) / 100).formatted(.currency(code: "USD"))
    }

    var body: some View {
        let months = BudgetMonth.trend(rows.map {
            LedgerEntry(day: $0.created, description: "", cents: $0.category == "Expense" ? -$0.amount : $0.amount)
        }, through: now)
        Form {
            if let current = months.last {
                Section(current.id.formatted(.dateTime.month(.wide).year())) {
                    if current.count == 0 {
                        Text("No entries this month. Add income or expenses in Daily log or import CSV.")
                    } else {
                        LabeledContent("Income", value: usd(current.income))
                        LabeledContent("Spent", value: usd(current.spending))
                        LabeledContent("Cash flow", value: usd(current.income - current.spending))
                        if limit > 0 {
                            let remaining = limit - current.spending
                            ProgressView(value: min(1.0, Double(current.spending) / Double(limit))) {
                                Text(remaining < 0 ? "Over budget by " + usd(-remaining) : usd(remaining) + " remaining")
                            }.tint(remaining < 0 ? Color.red : Color.yellow)
                        }
                    }
                    Text("Only recorded amounts through today. Missing entries affect these totals.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            Section("Monthly spending limit • this device") {
                LabeledContent("Each month", value: limit > 0 ? usd(limit) : "No limit")
                TextField("New limit in USD", text: $input).keyboardType(.decimalPad)
                Button("Save limit") {
                    guard let cents = BudgetMonth.limitCents(input) else {
                        error = "Enter $0.01 to $10,000,000 without thousands separators."
                        return
                    }
                    limit = cents
                    input = ""
                    error = ""
                }.disabled(input.isEmpty)
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                if limit > 0 {
                    Button("Remove limit", role: .destructive) { limit = 0; input = ""; error = "" }
                }
            }
            Section("Six months • recorded spending") {
                if months.contains(where: { $0.count > 0 }) {
                    Chart(months) { month in
                        if month.count > 0 {
                            BarMark(x: .value("Month", month.id, unit: .month),
                                    y: .value("USD", Double(month.spending) / 100))
                                .foregroundStyle(Color.yellow)
                        }
                    }.frame(height: 160)
                    ForEach(months.reversed()) { month in
                        LabeledContent(month.id.formatted(.dateTime.month(.abbreviated).year()),
                                       value: month.count == 0 ? "No entries" : usd(month.spending))
                    }
                } else { Text("No recent income or expense entries.") }
            }
        }
        .navigationTitle("Monthly budget")
        .onAppear { now = Date() }
        .onChange(of: phase) { _, current in if current == .active { now = Date() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in now = Date() }
    }
}
