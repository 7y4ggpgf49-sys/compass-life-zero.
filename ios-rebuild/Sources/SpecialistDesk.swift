import SwiftUI
import SwiftData

private enum Specialist: String, CaseIterable, Identifiable {
    case chief = "Chief of Staff", planner = "Secretary", finance = "Finance", career = "Career"
    case projects = "Projects", wellness = "Wellness", research = "Research"
    var id: String { rawValue }
    static let briefing: [Self] = [.planner, .finance, .career, .wellness]
}

struct SpecialistDesk: View {
    @Environment(\.modelContext) private var db
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Query(sort: \CompassGoal.updatedAt, order: .reverse) private var goals: [CompassGoal]
    @Query private var plans: [TaskPlan]
    @Query(sort: \DailyRecord.created, order: .reverse) private var records: [DailyRecord]
    @AppStorage("compass.monthlyBudgetCents") private var limit = 0
    @State private var selected: Set<Specialist> = [.planner]
    @State private var title = ""
    @State private var topic = ""
    @State private var error = ""
    @State private var result = ""

    var body: some View {
        Form {
            Section {
                TextField("Mission title (optional)", text: $title)
                ForEach(Specialist.allCases) { role in
                    Toggle(role.rawValue, isOn: Binding(
                        get: { selected.contains(role) },
                        set: { enabled in
                            if enabled { selected.insert(role) } else { selected.remove(role) }
                        }))
                }
                if selected.contains(.research) { TextField("Search Studio drafts", text: $topic) }
                Button("Run and save local report", action: run).disabled(selected.isEmpty)
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            } footer: {
                Text("Uses Compass records only. Chief of Staff includes Secretary, Finance, Career and Wellness. Reports are stored in Daily log until deleted. No online search, AI requests or external actions.")
            }
            if !result.isEmpty {
                Section("Latest report") { Text(result).textSelection(.enabled) }
            }
            Section("Report history") {
                ForEach(records.filter { $0.category == "Mission report" }) { row in
                    DisclosureGroup {
                        Text(row.note).textSelection(.enabled)
                        Button("Delete report", role: .destructive) {
                            db.delete(row)
                            do {
                                try db.save()
                                if result == row.note { result = "" }
                            } catch { db.rollback(); self.error = error.localizedDescription }
                        }
                    } label: {
                        VStack(alignment: .leading) {
                            Text(String(row.note.prefix { !$0.isNewline }))
                            Text(row.created.formatted()).font(.caption)
                        }
                    }
                }
            }
        }.navigationTitle("Local specialists")
    }

    private func run() {
        let now = Date()
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        var steps = selected
        var sections = [name.isEmpty ? "Mission report" : String(name.prefix(100)), now.formatted()]
        if steps.remove(.chief) != nil {
            steps.formUnion(Specialist.briefing)
            let overdue = tasks.filter { !$0.isComplete && $0.dueDate < Calendar.current.startOfDay(for: now) }
            let next = overdue.first.map { "Review “\($0.title.prefix(120))” first." } ?? "No overdue Compass tasks."
            sections.append("Chief of Staff • \(overdue.count) overdue\n" + next)
        }
        for role in Specialist.allCases where steps.contains(role) {
            sections.append(role.rawValue + "\n" + report(role, now: now))
        }
        result = sections.joined(separator: "\n\n")
        let context = ModelContext(db.container)
        context.insert(DailyRecord("Mission report", result, 0))
        do { try context.save(); error = "" }
        catch { self.error = "Report was not saved. " + error.localizedDescription }
    }

    private func report(_ role: Specialist, now: Date) -> String {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let start = cal.date(byAdding: .day, value: -6, to: today) ?? today
        let week = records.filter { $0.created >= start && $0.created <= now }
        let open = goals.filter { !$0.isComplete }
        func list(_ rows: [String], _ empty: String) -> String {
            rows.isEmpty ? empty : rows.map { "• " + $0 }.joined(separator: "\n")
        }
        switch role {
        case .planner:
            let high = Set(plans.filter { $0.priority == 2 }.map(\.taskID))
            let upcoming = tasks.filter { !$0.isComplete }.prefix(7).map { task in
                let flag = high.contains(task.id) ? " • high priority" : ""
                return "\(task.dueDate.formatted(date: .abbreviated, time: .omitted)) • \(task.title.prefix(120))" + flag
            }
            return list(upcoming, "No open Compass tasks.")
        case .finance:
            func total(_ rows: [DailyRecord], _ kind: String) -> Decimal {
                rows.filter { $0.category == kind }.reduce(Decimal(0)) { $0 + Decimal($1.amount) }
            }
            func money(_ cents: Decimal) -> String { (cents / 100).formatted(.currency(code: "USD")) }
            let income = total(week, "Income"), expenses = total(week, "Expense")
            let month = records.filter { $0.created <= now && cal.isDate($0.created, equalTo: now, toGranularity: .month) }
            let budget = limit > 0 ? "\nMonthly budget remaining " + money(Decimal(limit) - total(month, "Expense")) : ""
            return "Last seven days including today • income \(money(income)), expenses \(money(expenses)), net \(money(income - expenses)). Missing records affect totals." + budget
        case .career:
            let career = open.filter { goal in
                ["career", "learning", "job", "course", "training", "interview"].contains { (goal.title + " " + goal.detail).localizedCaseInsensitiveContains($0) }
            }
            return list(career.prefix(8).map { "\($0.title.prefix(100)) • \($0.detail.prefix(140))" }, "No open goals matching career or learning keywords.")
        case .projects:
            let linked = Dictionary(grouping: plans, by: \.goalID)
            let rows = open.compactMap { goal -> String? in
                guard let links = linked[goal.id] else { return nil }
                let ids = Set(links.map(\.taskID))
                let items = tasks.filter { ids.contains($0.id) }
                guard !items.isEmpty else { return nil }
                let next = items.first { !$0.isComplete }.map { String($0.title.prefix(100)) } ?? "All linked tasks complete"
                return "\(goal.title.prefix(100)) • \(items.filter(\.isComplete).count)/\(items.count) complete • \(next)"
            }
            return list(Array(rows.prefix(8)), "No open goals with linked milestones. Link tasks in Progress.")
        case .wellness:
            let earlier = cal.date(byAdding: .day, value: -7, to: start) ?? start
            let previous = records.filter { $0.created >= earlier && $0.created < start }
            let rows = ["Water (oz)", "Protein (g)", "Sleep (min)", "Training (min)", "Mood (1–10)"].map { kind in
                func summary(_ rows: [DailyRecord]) -> String {
                    let items = rows.filter { $0.category == kind }
                    guard !items.isEmpty else { return "unknown" }
                    let days = Set(items.map { cal.startOfDay(for: $0.created) }).count
                    let average = items.reduce(0.0) { $0 + Double($1.amount) } / Double(items.count)
                    return String(format: "%.1f (%d days)", average, days)
                }
                return kind + " • " + summary(week) + " vs " + summary(previous)
            }
            return "Average per entry, last seven days vs prior week\n" + rows.joined(separator: "\n")
        case .research:
            let query = topic.trimmingCharacters(in: .whitespacesAndNewlines)
            let drafts = records.lazy.filter { $0.category == "Draft" && (query.isEmpty || $0.note.localizedCaseInsensitiveContains(query)) }
            return list(Array(drafts.prefix(5)).map { String($0.note.prefix(350)) }, "No matching saved Studio drafts.")
        case .chief: return "" // Expanded once in run() to avoid duplicate findings.
        }
    }
}
