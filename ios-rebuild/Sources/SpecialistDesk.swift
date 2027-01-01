import SwiftUI
import SwiftData

enum Specialist: String, CaseIterable, Identifiable, Codable {
    case chief = "Chief of Staff", planner = "Secretary", finance = "Finance", career = "Career"
    case fitness = "Fitness coach", creative = "Creative assistant"
    case projects = "Projects", wellness = "Wellness", research = "Research"
    var id: String { rawValue }
    static let briefing: [Self] = [.planner, .finance, .career, .wellness]
}

// Each local record keeps a unique recovery identity and an immutable copy of
// the run inputs. Reports can be rerun even after a template has been deleted.
private struct MissionInputs: Codable {
    let title: String
    let roles: Set<Specialist>
    let search: String

    func identity() throws -> String {
        let encoded = try JSONEncoder().encode(self).base64EncodedString()
        return "mission:\(UUID().uuidString):" + encoded
    }

    static func read(_ record: DailyRecord) -> Self? {
        guard let key = record.sourceID, key.hasPrefix("mission:"),
              let encoded = key.split(separator: ":").last,
              let data = Data(base64Encoded: String(encoded)),
              let inputs = try? JSONDecoder().decode(Self.self, from: data),
              !inputs.roles.isEmpty else { return nil }
        return inputs
    }

    var detail: String {
        let names = Specialist.allCases.filter { roles.contains($0) }.map(\.rawValue).joined(separator: ", ")
        return search.isEmpty ? names : names + " • Draft search “" + search + "”"
    }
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
    @State private var historySearch = ""
    @State private var notice = ""

    private var remoteRoles: [Specialist] {
        var ordered = Specialist.allCases.filter { selected.contains($0) && $0 != .chief }
        if selected.contains(.chief) { ordered.append(.chief) }
        return ordered
    }

    private var inputs: MissionInputs {
        MissionInputs(title: title.trimmingCharacters(in: .whitespacesAndNewlines), roles: selected,
                      search: selected.contains(.research) ? topic.trimmingCharacters(in: .whitespacesAndNewlines) : "")
    }

    private var templates: [DailyRecord] { records.filter { $0.category == "Mission template" } }

    private var history: [DailyRecord] {
        records.filter { row in
            guard row.category == "Mission report" else { return false }
            return historySearch.isEmpty || row.note.localizedCaseInsensitiveContains(historySearch)
        }
    }

    var body: some View {
        CompassForm {
            NavigationLink("Mission Control") { AgentDesk() }
            MissionSchedules(inputs:inputs)
            MissionRecoveryList(records: records.filter { $0.category == "Mission progress" })
            if !templates.isEmpty { templateList }
            Section {
                TextField("Mission title (optional)", text: $title).guideField("Mission title (optional)",empty:title.isEmpty)
                HStack {
                    Label("\(selected.count) specialists",systemImage:"person.3.fill")
                    Spacer()
                    Menu("Team") {
                        Button("Planner only") { selected = [.planner] }
                        Button("Research only") { selected = [.research] }
                        Button("All roles") { selected = Set(Specialist.allCases) }
                        Button("Clear selection") { selected = [] }
                    }
                }
                ForEach(Specialist.allCases) { role in
                    Toggle(role.rawValue, isOn: Binding(
                        get: { selected.contains(role) },
                        set: { enabled in
                            if enabled { selected.insert(role) } else { selected.remove(role) }
                        }))
                }
                if selected.contains(.research) { TextField("Search Studio drafts", text: $topic) }
                Button("Save named template") { saveTemplate() }.disabled(selected.isEmpty || inputs.title.isEmpty)
                Button("Run and save local report") { run(inputs) }.disabled(selected.isEmpty)
                if !notice.isEmpty { Text(notice).font(.caption) }
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
            } footer: {
                Text("Uses Compass records only. Chief of Staff includes Secretary, Finance, Career and Wellness. Reports are stored in Daily log until deleted. No online search, AI requests or external actions.")
            }
            Section {
                NavigationLink {
                    RemoteMission(roles: remoteRoles, localReport: result)
                } label: {
                    Label("Review an AI mission", systemImage: "arrow.triangle.branch")
                }.disabled(selected.isEmpty)
            } footer: {
                Text("Uses the selected roles in order, with Chief of Staff last. Approve individual questions or authorize one sequence. Local reports are optional and stay private until you add and send them.")
            }
            if !result.isEmpty {
                Section("Latest report") { Text(result).textSelection(.enabled) }
            }
            Section("Report history") {
                TextField("Search saved reports", text: $historySearch)
                if history.isEmpty { Text("No matching reports.").foregroundStyle(.secondary) }
                ForEach(history) { row in
                    DisclosureGroup {
                        if let config = MissionInputs.read(row) {
                            Text(config.detail).font(.caption)
                            Button("Rerun with current records") { run(config) }
                            Button("Load settings") { load(config) }
                        }
                        if row.sourceID?.hasPrefix("specialist:") == true {
                            NavigationLink("Start another mission with this output available") {
                                RemoteMission(roles: remoteRoles, localReport: row.note)
                            }.disabled(selected.isEmpty)
                        }
                        Text(verbatim: row.note).textSelection(.enabled)
                        ShareLink(item: row.note)
                        NavigationLink("Build linked tasks from report") { MissionTaskBuilder(reports: [row.note]) }
                        NavigationLink("Create follow-up task") { FollowUpEditor(seed:String(row.note.prefix(90))) }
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
        }.pageIdentity("SpecialistDesk").navigationTitle("Specialists")
    }

    private var templateList: some View {
        Section("Saved missions") {
            ForEach(templates) { row in
                DisclosureGroup(row.note) {
                    if let config = MissionInputs.read(row) {
                        Text(config.detail)
                        Button("Run with current records") { run(config) }
                        Button("Load settings") { load(config) }
                    } else { Text("Template settings unavailable.") }
                    Button("Delete template", role: .destructive) {
                        db.delete(row)
                        do { try db.save(); notice = "Template removed. Reports kept." }
                        catch { db.rollback(); self.error = error.localizedDescription }
                    }
                }
            }
        }
    }

    private func load(_ config: MissionInputs) {
        title = config.title
        selected = config.roles
        topic = config.search
        notice = "Loaded. Change the title to save a new template."
        error = ""
    }

    private func saveTemplate() {
        let config = inputs
        notice = ""
        guard config.title.count <= 100, config.search.count <= 300 else {
            error = "Use up to 100 characters for the title and 300 for the draft search."
            return
        }
        guard !templates.contains(where: { $0.note.localizedCaseInsensitiveCompare(config.title) == .orderedSame }) else {
            error = "Choose a different template name."
            return
        }
        do {
            let row = DailyRecord("Mission template", config.title, 0)
            row.sourceID = try config.identity()
            let context = ModelContext(db.container)
            context.insert(row)
            try context.save()
            notice = "Saved “" + config.title + "” on this device."
            error = ""
        } catch { self.error = error.localizedDescription }
    }

    private func run(_ config: MissionInputs) {
        notice = ""
        guard config.title.count <= 100, config.search.count <= 300 else {
            error = "Use up to 100 characters for the title and 300 for the draft search."
            return
        }
        let now = Date()
        result = MissionRenderer(tasks:tasks,goals:goals,plans:plans,records:records,limit:limit).render(config,now:now)
        let context = ModelContext(db.container)
        do {
            let row = DailyRecord("Mission report", result, 0)
            row.sourceID = try config.identity()
            context.insert(row)
            try context.save()
            error = ""
            notice = "Saved a fresh report."
        }
        catch { self.error = "Report was not saved. " + error.localizedDescription }
    }

}

private struct MissionRenderer {
    let tasks: [CompassTask]
    let goals: [CompassGoal]
    let plans: [TaskPlan]
    let records: [DailyRecord]
    let limit: Int
    func render(_ config:MissionInputs,now:Date) -> String {
        let name = config.title
        var steps = config.roles
        var sections = [name.isEmpty ? "Mission report" : String(name.prefix(100)), now.formatted()]
        if steps.remove(.chief) != nil {
            steps.formUnion(Specialist.briefing)
            let overdue = tasks.filter { !$0.isComplete && $0.dueDate < Calendar.current.startOfDay(for: now) }
            let next = overdue.first.map { "Review “\($0.title.prefix(120))” first." } ?? "No overdue Compass tasks."
            sections.append("Chief of Staff • \(overdue.count) overdue\n" + next)
        }
        for role in Specialist.allCases where steps.contains(role) {
            sections.append(role.rawValue + "\n" + report(role, now: now, topic: config.search))
        }
        return sections.joined(separator: "\n\n")
    }

    private func report(_ role: Specialist, now: Date, topic: String) -> String {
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
        case .fitness:
            let sessions = week.filter { $0.category == "Training (min)" && $0.amount > 0 }
            let days = Set(sessions.map { DailyHabit.key($0.created) }).count
            let total = sessions.reduce(0.0) { $0 + Double($1.amount) }
            let recommendation = days == 0 ? "If comfortable, start with a short walk and record how it felt." :
                days >= 5 ? "Consider a recovery day. Adjust effort to comfort." : "Choose a repeatable session and leave recovery time between harder days."
            return "\(days) logged days • \(Int(total.rounded())) minutes this week.\n" + recommendation
        case .creative:
            let subject = week.first(where: { $0.category == "Draft" }).map { String($0.note.prefix(140)) } ?? open.first?.title ?? "a change you want to make"
            return "Creative brief • \(subject)\nOpen with a scene showing the problem. Contrast two possible outcomes. Close with one small decision for the reader.\nAlternative formats • short script, before-and-after storyboard, or letter from your future self."
        case .research:
            let query = topic.trimmingCharacters(in: .whitespacesAndNewlines)
            let drafts = records.lazy.filter { $0.category == "Draft" && (query.isEmpty || $0.note.localizedCaseInsensitiveContains(query)) }
            return list(Array(drafts.prefix(5)).map { String($0.note.prefix(350)) }, "No matching saved Studio drafts.")
        case .chief: return "" // Expanded once in run() to avoid duplicate findings.
        }
    }
}

private struct MissionSchedules: View {
    let inputs: MissionInputs
    @Environment(\.modelContext) private var db
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Specialist schedule" },sort:\DailyRecord.created) private var jobs: [DailyRecord]
    @State private var when = Date().addingTimeInterval(3600)
    @State private var interval = 0
    @State private var status = ""
    var body: some View {
        Section("Scheduled specialists") {
            DisclosureGroup("Assign the selected roles") {
                Text(inputs.detail)
                Text("Runs on this device while Compass is active. Missed dates combine. No remote calls.")
                DatePicker("Starting",selection:$when,in:Date.now...)
                Picker("Repeat",selection:$interval) {
                    Text("Once").tag(0); Text("Daily").tag(1); Text("Weekly").tag(7)
                }
                Button("Schedule local report") {
                    do {
                        let row = DailyRecord("Specialist schedule",inputs.title,interval)
                        row.sourceID = try inputs.identity()
                        row.created = when
                        db.insert(row)
                        try db.save()
                        status = "Scheduled."
                    } catch { db.rollback(); status = error.localizedDescription }
                }.disabled(inputs.roles.isEmpty || inputs.title.isEmpty || inputs.title.count > 100 || inputs.search.count > 300 || when <= Date.now)
            }
            ForEach(jobs) { job in
                DisclosureGroup(job.note) {
                    Text(job.created.formatted())
                    if let inputs = MissionInputs.read(job) { Text(inputs.detail) }
                    Button("Run now without moving schedule") {
                        do {
                            guard let id = job.sourceID else { throw CocoaError(.fileReadCorruptFile) }
                            try ScheduledMissions.process(db.container,manual:id)
                            status = "See Report history."
                        } catch { status = error.localizedDescription }
                    }
                    Button(job.amount < 0 ? "Resume" : "Pause") {
                        job.amount = -1 - job.amount
                        save()
                    }
                    Button("Remove schedule",role:.destructive) { db.delete(job); save() }
                }.buttonStyle(.borderless)
            }
            if !status.isEmpty { Text(status) }
        }
    }
    private func save() {
        do { try db.save(); status = "Saved." }
        catch { db.rollback(); status = error.localizedDescription }
    }
}

enum ScheduledMissions {
    @MainActor static func process(_ container:ModelContainer,manual:String? = nil) throws {
        let db = ModelContext(container)
        db.autosaveEnabled = false
        let now = Date()
        let schedules = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Specialist schedule" }))
        let due = schedules.filter { item in
            if let manual { return item.sourceID == manual }
            return item.created <= now && [0,1,7].contains(item.amount)
        }
        guard !due.isEmpty else { if manual != nil { throw CocoaError(.fileNoSuchFile) }; return }
        let renderer = MissionRenderer(tasks:try db.fetch(FetchDescriptor<CompassTask>(sortBy:[SortDescriptor(\.dueDate)])),
            goals:try db.fetch(FetchDescriptor<CompassGoal>(sortBy:[SortDescriptor(\.updatedAt,order:.reverse)])),
            plans:try db.fetch(FetchDescriptor<TaskPlan>()),
            records:try db.fetch(FetchDescriptor<DailyRecord>(sortBy:[SortDescriptor(\.created,order:.reverse)])),
            limit:UserDefaults.standard.integer(forKey:"compass.monthlyBudgetCents"))
        for job in due {
            guard let config = MissionInputs.read(job) else { job.amount = -1; continue }
            let row = DailyRecord("Mission report",renderer.render(config,now:now),0)
            row.sourceID = try config.identity()
            db.insert(row)
            if manual != nil { continue }
            if job.amount == 0 { db.delete(job) }
            else { job.created = try TaskProgress.nextDue(from:job.created,every:job.amount,now:now) }
        }
        try db.save()
    }
}
