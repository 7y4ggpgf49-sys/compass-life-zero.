import SwiftUI
import SwiftData
import Charts

struct MonthlyBudget: View {
    @Query(filter: #Predicate<DailyRecord> { $0.category == "Expense" || $0.category == "Income" })
    private var rows: [DailyRecord]
    @AppStorage("compass.monthlyBudgetCents") private var limit = 0
    @State private var selectedMonth: Date?
    @AppStorage("saved.MonthlyBudget.metric") private var metric = "Spending"
    private func measure(_ month: BudgetMonth) -> Int {
        switch metric {
        case "Income": return month.income
        case "Net": return month.income - month.spending
        default: return month.spending
        }
    }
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
        CompassForm("MonthlyBudget",["Monthly spending limit • this device", "Six months • select a bar"]) {
            if let current = months.last {
                Section(current.id.formatted(.dateTime.month(.wide).year())) {
                    if current.count == 0 {
                        Text("No entries this month. Add income or expenses in Daily log or import CSV.")
                    } else {
                        LabeledContent("Income", value: usd(current.income))
                        LabeledContent("Spent", value: usd(current.spending))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Recorded cash flow").font(.caption)
                            Text(usd(current.income - current.spending))
                                .font(.title.bold()).monospacedDigit().foregroundStyle(dashboardAccent)
                        }.listRowBackground(CompassPane().fridayLens())
                        if limit > 0 {
                            let remaining = limit - current.spending
                            ProgressView(value: min(1.0, Double(current.spending) / Double(limit))) {
                                Text(remaining < 0 ? "Over budget by " + usd(-remaining) : usd(remaining) + " remaining")
                            }.tint(remaining < 0 ? Color.orange : dashboardAccent)
                            if remaining > 0, let days = Calendar.current.range(of: .day, in: .month, for: now) {
                                let left = max(1, days.count - Calendar.current.component(.day, from: now) + 1)
                                Text(usd(remaining / left) + " per day if divided evenly over \(left) days including today.")
                                    .font(.caption).foregroundStyle(dashboardAccent)
                            }
                        }
                    }
                    Text("Only recorded amounts through today. Missing entries affect these totals.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            NavigationLink("Manage spending alerts") { NativeAlerts() }
            Section("Monthly spending limit • this device") {
                LabeledContent("Each month", value: limit > 0 ? usd(limit) : "No limit")
                LifeFill(field:"limit",target:$input)
                TextField("New limit in USD", text: $input).guideField("New limit in USD",empty:input.isEmpty).keyboardType(.decimalPad)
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
            }.id("Monthly spending limit • this device")
            Section("Six months • select a bar") {
                if months.contains(where: { $0.count > 0 }) {
                    Picker("Trend", selection: $metric) {
                        ForEach(["Spending", "Income", "Net"], id: \.self) { Text($0) }
                    }.pickerStyle(.segmented)
                    if let selectedMonth, let selected = months.first(where: { Calendar.current.isDate($0.id, equalTo: selectedMonth, toGranularity: .month) }) {
                        LabeledContent(selected.id.formatted(.dateTime.month(.wide).year()), value: selected.count == 0 ? "No entries" : usd(measure(selected)))
                    }
                    Chart(months) { month in
                        if month.count > 0 {
                            BarMark(x: .value("Month", month.id, unit: .month),
                                    y: .value("USD", Double(measure(month)) / 100))
                                .foregroundStyle(measure(month) < 0 ? Color.orange : dashboardAccent)
                                .cornerRadius(5)
                        }
                    }
                    .chartXSelection(value: $selectedMonth)
                    .frame(height: 145)
                    ForEach(months.reversed()) { month in
                        LabeledContent(month.id.formatted(.dateTime.month(.abbreviated).year()),
                                       value: month.count == 0 ? "No entries" : usd(measure(month)))
                    }
                } else { Text("No recent income or expense entries.") }
            }.id("Six months • select a bar")
        }
        .tint(dashboardAccent)
        .pageIdentity("MonthlyBudget").navigationTitle("Monthly budget")
        .onChange(of:limit) { _,_ in
            if AlertHub.shared.isEnabled(.finance) { Task { await AlertHub.shared.refresh() } }
        }
        .onAppear { now = Date() }
        .onChange(of: phase) { _, current in if current == .active { now = Date() } }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in now = Date() }
    }
}
