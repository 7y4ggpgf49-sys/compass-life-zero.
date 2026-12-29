import SwiftUI
import SwiftData
import Charts

private enum TrendMetric: String {
    case spending = "Spending", net = "Net cash flow"
    case training = "Training (min)", sleep = "Sleep (min)", water = "Water (oz)"
    case tasks = "Tasks marked complete"

    var money: Bool { self == .spending || self == .net }
    func display(_ value: Int) -> String {
        if money { return (Decimal(value) / 100).formatted(.currency(code: "USD")) }
        let unit = self == .water ? " oz" : self == .tasks ? "" : " min"
        return value.formatted() + unit
    }
}

private struct TrendDay: Identifiable {
    let id: Date
    let logs: [DailyRecord]
    let tasks: [CompassTask]

    func entries(_ metric: TrendMetric) -> [DailyRecord] {
        logs.filter { row in
            switch metric {
            case .spending: return row.category == "Expense"
            case .net: return row.category == "Expense" || row.category == "Income"
            case .tasks: return false
            default: return row.category == metric.rawValue
            }
        }
    }

    func value(_ metric: TrendMetric) -> Int? {
        if metric == .tasks { return tasks.filter { $0.isComplete }.count }
        let rows = entries(metric)
        guard !rows.isEmpty else { return nil }
        return rows.reduce(0) { sum, row in
            sum + (metric == .net && row.category == "Expense" ? -row.amount : row.amount)
        }
    }
}

struct TrendsDashboard: View {
    @Query(sort: \DailyRecord.created, order: .reverse) private var logs: [DailyRecord]
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Environment(\.calendar) private var calendar
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var phase
    @AppStorage("saved.TrendsDashboard.length") private var length = 7
    @AppStorage("trends.money") private var money = TrendMetric.spending
    @AppStorage("trends.wellness") private var wellness = TrendMetric.training
    @State private var selected: Date?
    @State private var now = Date()

    private func days(through now: Date) -> [TrendDay] {
        let end = calendar.startOfDay(for: now)
        let dates = ((1 - length)...0).compactMap { calendar.date(byAdding: .day, value: $0, to: end) }
        guard let start = dates.first else { return [] }
        let daily = Dictionary(grouping: logs.filter { $0.created >= start && $0.created <= now }) {
            calendar.startOfDay(for: $0.created)
        }
        let due = Dictionary(grouping: tasks.filter { $0.dueDate >= start && $0.dueDate <= now }) {
            calendar.startOfDay(for: $0.dueDate)
        }
        return dates.map { TrendDay(id: $0, logs: daily[$0] ?? [], tasks: due[$0] ?? []) }
    }

    var body: some View {
        let data = days(through: max(now, Date()))
        CompassForm("TrendsDashboard",["Review period", "Cash flow", "Wellness", "Tasks by due date"]) {
            Section("Review period") {
                if typeSize.isAccessibilitySize { rangePicker.pickerStyle(.menu) }
                else { rangePicker.pickerStyle(.segmented) }
                if let start = data.first?.id, let end = data.last?.id {
                    DatePicker("Inspect day", selection: Binding(
                        get: { focus(in: data)?.id ?? end },
                        set: { selected = calendar.startOfDay(for: $0) }
                    ), in: start...end, displayedComponents: .date)
                }
                Text("Select a bar or choose a day to inspect the same date across all three charts.")
                    .font(.footnote)
            }.id("Review period")
            Section("Cash flow") {
                metricPicker("Money", selection: $money, options: [.spending, .net])
                chart(data, metric: money)
                Text("Recorded income minus expenses gives net cash flow. Amounts come from your daily log, including imports.").font(.footnote)
                NavigationLink("Monthly budget") { MonthlyBudget() }
            }.id("Cash flow")
            Section("Wellness") {
                metricPicker("Measure", selection: $wellness, options: [.training, .sleep, .water])
                chart(data, metric: wellness)
                NavigationLink("Wellness history") { WellnessHistory() }
            }.id("Wellness")
            Section("Tasks by due date") {
                let due = data.flatMap(\.tasks)
                if !due.isEmpty {
                    let done = due.filter { $0.isComplete }.count
                    ProgressView(value: Double(done), total: Double(due.count)) {
                        Text("\(done) of \(due.count) due tasks complete")
                    }.accessibilityValue("\(done) of \(due.count)")
                }
                chart(data, metric: .tasks)
                Text("Tasks due through now, grouped by due date and shown with their current completion status.").font(.footnote)
            }.id("Tasks by due date")
        }
        .pageIdentity("TrendsDashboard").navigationTitle("Daily trends")
        .tint(dashboardAccent)
        .onChange(of: length) { _,_ in selected = nil }
        .task(id: phase) {
            guard phase == .active else { return }
            while !Task.isCancelled {
                let current = Date()
                if !calendar.isDate(current, inSameDayAs: now) { selected = nil }
                now = current
                do { try await Task.sleep(for: .seconds(60)) } catch { return }
            }
        }
    }

    private var rangePicker: some View {
        Picker("Days", selection: $length) {
            ForEach([7,30,90], id: \.self) { count in Text("\(count) days").tag(count) }
        }
    }

    private func metricPicker(_ title: String, selection: Binding<TrendMetric>, options: [TrendMetric]) -> some View {
        Picker(title, selection: selection) {
            ForEach(options, id: \.self) { option in Text(option.rawValue).tag(option) }
        }
    }

    private func focus(in data: [TrendDay]) -> TrendDay? {
        if let selected, let day = data.first(where: { calendar.isDate($0.id, inSameDayAs: selected) }) {
            return day
        }
        return data.last
    }

    @ViewBuilder private func chart(_ data: [TrendDay], metric: TrendMetric) -> some View {
        let values = data.compactMap { $0.value(metric) }
        let empty = metric == .tasks ? data.allSatisfy { $0.tasks.isEmpty } : values.isEmpty
        if empty {
            Text(metric == .tasks ? "No tasks due in this period." : "No entries in this period.")
                .foregroundStyle(.secondary)
        } else if let day = focus(in: data) {
            VStack(alignment: .leading, spacing: 4) {
                Text("\(metric.rawValue) · \(length) days").font(.subheadline).fridayLens()
                Text(metric.display(values.reduce(0,+)))
                    .font(.title.bold()).monospacedDigit().foregroundStyle(dashboardAccent)
                if metric != .tasks {
                    Text("\(values.count) days logged").font(.caption).foregroundStyle(.secondary).fridayLens()
                }
            }.accessibilityElement(children: .combine).listRowBackground(CompassPane().fridayLens())
            TrendPlot(days: data, metric: metric, focused: day.id, selected: $selected)
            NavigationLink {
                TrendDetails(day: day, metric: metric)
            } label: {
                VStack(alignment: .leading, spacing: 4) {
                    Text(day.id.formatted(date: .abbreviated, time: .omitted)).font(.caption).fridayLens()
                    Text(day.value(metric).map(metric.display) ?? "No entry").font(.headline.monospacedDigit()).fridayLens()
                    Text(metric == .tasks ? "View tasks due" : "View entries").font(.subheadline)
                }
            }
        }
    }
}

private struct TrendPlot: View {
    let days: [TrendDay]
    let metric: TrendMetric
    let focused: Date
    @Binding var selected: Date?

    var body: some View {
        Chart {
            ForEach(days) { day in
                let amount = day.value(metric)
                let value = Double(amount ?? 0) / (metric.money ? 100 : 1)
                BarMark(x: .value("Day", day.id, unit: .day), y: .value(metric.rawValue, value))
                    .foregroundStyle(day.id == focused ? Color.white : dashboardAccent)
                    .accessibilityLabel(Text(day.id.formatted(date: .abbreviated, time: .omitted)))
                    .accessibilityValue(Text(amount.map(metric.display) ?? "No entry"))
            }
            RuleMark(x: .value("Selected", focused, unit: .day))
                .lineStyle(StrokeStyle(lineWidth: 2, dash: [4,3]))
                .foregroundStyle(.secondary)
                .accessibilityLabel(Text("Selected date"))
        }
        .frame(height: 165)
        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
        .chartXSelection(value: Binding<Date?>(get: { selected }, set: { if let date = $0 { selected = date } }))
    }
}

private struct TrendDetails: View {
    let day: TrendDay
    let metric: TrendMetric

    var body: some View {
        CompassList {
            if let value = day.value(metric) {
                VStack(alignment:.leading) {
                    Text(metric.rawValue).font(.caption)
                    Text(metric.display(value)).font(.largeTitle.bold()).monospacedDigit()
                    ShareLink(item:day.id.formatted(date:.long,time:.omitted) + " · " + metric.rawValue + " · " + metric.display(value))
                }.padding().compassCard().fridayLens()
            }
            Section(day.id.formatted(date: .long, time: .omitted)) {
                if metric == .tasks {
                    if day.tasks.isEmpty { Text("No tasks due.") }
                    ForEach(day.tasks) { task in
                        VStack(alignment: .leading) {
                            Text(task.title)
                            Text(task.isComplete ? "Complete" : "Open").font(.caption).fridayLens()
                        }.accessibilityElement(children: .combine)
                    }
                } else {
                    let entries = day.entries(metric)
                    if entries.isEmpty { Text("No entries recorded.") }
                    ForEach(entries) { row in
                        VStack(alignment: .leading) {
                            Text(row.category).font(.caption).fridayLens()
                            Text(metric.display(row.amount)).font(.headline.monospacedDigit()).fridayLens()
                            if !row.note.isEmpty { Text(row.note) }
                        }.accessibilityElement(children: .combine)
                    }
                }
            }
        }.pageIdentity("TrendDetails").navigationTitle(metric == .tasks ? "Tasks due" : metric.rawValue)
    }
}
