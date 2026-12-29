import SwiftUI
import SwiftData

struct ReviewTools: View {
    private func path(_ icon:String,_ name:String,_ detail:String) -> some View {
        HStack(alignment:.top,spacing:14) {
            Image(systemName:icon).font(.title2)
            VStack(alignment:.leading,spacing:6) {
                Text(name).font(.headline)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName:"chevron.right")
        }.multilineTextAlignment(.leading).padding().compassCard().fridayLens()
    }
    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:20) {
                Text("What are you reviewing?").font(.title2.bold())
                NavigationLink { TrainingReview() } label: {
                    path("figure.strengthtraining.traditional","Adaptive training and strength","Log a session and compare effort with recent training.")
                }
                NavigationLink { SourceReview() } label: {
                    path("text.magnifyingglass","Evidence review","Inspect linked reports before recording your conclusions.")
                }
                NavigationLink { DecisionReview() } label: {
                    path("scalemass","Decision assistant","Compare bills, spending goals and commitments.")
                }
            }.padding()
        }.background { CompassSky() }.pageIdentity("ReviewTools").navigationTitle("Review tools")
    }
}

struct TrainingReview: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \DailyRecord.created) private var logs: [DailyRecord]
    @Query private var tasks: [CompassTask]
    @AppStorage("saved.ReviewTools.minutes") private var minutes = 45
    @State private var effort = 5
    @State private var sessions = 4
    @AppStorage("saved.ReviewTools.limit") private var limit = 45
    @State private var start = Date().addingTimeInterval(3600)
    @State private var exercise = ""
    @State private var weight = 0.0
    @State private var reps = 8
    @State private var message = ""

    private func recent(_ category: String, days: Int) -> [DailyRecord] {
        let cal = Calendar.current
        let since = cal.date(byAdding: .day, value: 1 - days, to: cal.startOfDay(for: Date())) ?? Date()
        return logs.filter { $0.category == category && $0.created >= since && $0.created <= Date() }
    }

    private var draft: [(date: Date, title: String)] {
        let workouts = recent("Training (min)", days: 7)
        let scores = workouts.compactMap { record -> Int? in
            guard record.note.hasPrefix("Session effort "), record.note.hasSuffix("/10") else { return nil }
            return Int(record.note.dropFirst("Session effort ".count).dropLast(3))
        }.filter { (1...10).contains($0) }
        let high = !scores.isEmpty && scores.reduce(0, +) >= 8 * scores.count
        let maximum = min(limit, high ? 35 : workouts.isEmpty ? 30 : 60)
        let kinds = sessions == 5 ? ["Strength","Boxing","Recovery","Strength","Boxing"] : ["Strength","Boxing","Strength","Boxing"]
        return (0..<sessions).compactMap { i in
            guard let date = Calendar.current.date(byAdding: .day, value: i * 7 / sessions, to: start) else { return nil }
            let duration = kinds[i] == "Recovery" ? 20 : maximum
            return (date, "\(kinds[i]) session · \(duration) min")
        }
    }

    var body: some View {
        CompassForm("TrainingReview",["Record completed training", "Seven-day training draft"]) {
            HStack {
                Gauge(value:Double(effort),in:0...10) {
                    Text("Effort")
                } currentValueLabel: { Text(String(effort)) }.gaugeStyle(.accessoryCircular)
                VStack(alignment:.leading) {
                    Text("Session load").font(.caption)
                    Text("\(effort*minutes) · minutes × effort").font(.headline)
                }
            }.padding().compassCard()
            if !message.isEmpty { Text(message) }
            Section("Record completed training") {
                Stepper("\(minutes) minutes", value: $minutes, in: 1...360)
                Stepper("Effort \(effort)/10", value: $effort, in: 1...10)
                Button("Log session") {
                    context.insert(DailyRecord("Training (min)", "Session effort \(effort)/10", minutes))
                    save("Logged session in Daily log.")
                }
            }.id("Record completed training")
            Section("Seven-day training draft") {
                DatePicker("Start", selection: $start, in: Date.now...)
                Stepper("\(sessions) sessions", value: $sessions, in: 2...5)
                Stepper("Up to \(limit) min", value: $limit, in: 20...90, step: 5)
                Text("With no sessions logged this week, drafts cap at 30 minutes. Average recorded effort of 8 or above caps sessions at 35 minutes. Otherwise the cap is 60 minutes.")
                    .font(.caption)
                let plan = draft
                ForEach(plan.indices, id: \.self) { i in
                    Text(plan[i].date.formatted() + " · " + plan[i].title)
                }
                Text("Warm up. For strength use familiar movements at comfortable loads, stopping before failure. For boxing practice footwork and controlled technique. Recovery is easy mobility or walking. Review with your coach.")
                    .font(.footnote)
                Button("Add reviewed sessions to Tasks") {
                    let fresh = plan.filter { item in
                        !tasks.contains { task in
                            task.title == item.title && Calendar.current.isDate(task.dueDate, inSameDayAs: item.date)
                        }
                    }
                    for item in fresh { context.insert(CompassTask(title: item.title, dueDate: item.date)) }
                    save("Added \(fresh.count) sessions. Existing matches were skipped.")
                }.disabled(start < Date() || plan.count != sessions)
            }.id("Seven-day training draft")
            strength
        }.pageIdentity("TrainingReview").navigationTitle("Training")
    }

    private var strength: some View {
        Section("Strength • last 28 days") {
            TextField("Exercise", text: $exercise).guideField("Exercise",empty:exercise.isEmpty)
            Stepper("\(weight.formatted()) lb", value: $weight, in: 0...2000, step: 2.5)
            Stepper("\(reps) repetitions", value: $reps, in: 1...500)
            Button("Log set") {
                let name = exercise.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { message = "Enter an exercise."; return }
                context.insert(DailyRecord("Strength set", "\(name) · \(weight) lb × \(reps)", reps))
                save("Set saved.")
            }
            ForEach(reviews, id: \.self) { Text($0) }
            Text("Different rep counts and exercise variations are not equivalent strength tests.").font(.footnote)
        }
    }

    private var reviews: [String] {
        typealias Lift = (name: String, weight: Double, reps: Int, date: Date)
        let lifts: [Lift] = recent("Strength set", days: 28).compactMap { row in
            guard let gap = row.note.range(of: " · ", options: .backwards),
                  let weight = Double(String(row.note[gap.upperBound...].prefix { $0 != " " })) else { return nil }
            return (String(row.note[..<gap.lowerBound]), weight, row.amount, row.created)
        }
        func describe(_ lift: Lift) -> String { "\(lift.weight.formatted()) lb × \(lift.reps)" }
        let groups = Dictionary(grouping: lifts) { $0.name.lowercased() }
        return groups.keys.sorted().compactMap { key in
            guard let sets = groups[key], let first = sets.first, let last = sets.last,
                  let best = sets.max(by: { ($0.weight, $0.reps) < ($1.weight, $1.reps) }) else { return nil }
            let days = Set(sets.map { Calendar.current.startOfDay(for: $0.date) }).count
            return "\(last.name) · \(days) days · \(sets.count) sets\nFirst \(describe(first))\nLast \(describe(last))\nHighest \(describe(best))"
        }
    }

    private func save(_ text: String) {
        do { try context.save(); message = text }
        catch { context.rollback(); message = error.localizedDescription }
    }
}

private struct SourceReview: View {
    @Query(sort: \DailyRecord.created, order: .reverse) private var records: [DailyRecord]
    @State private var sourceSearch = ""
    var body: some View {
        CompassList("SourceReview",["Reports with links", "My assessments"]) {
            let reports = records.filter { $0.category == "Draft" && !Self.urls($0.note).isEmpty }
            if !reports.isEmpty {
                Label("\(reports.count) reports with sources",systemImage:"books.vertical").font(.headline)
                TextField("Find a report",text:$sourceSearch)
            }
            Section("Reports with links") {
                Text("Save a report from Research to Studio. Open and compare its sources before recording your assessment. Distinct hosts alone cannot establish independence.")
                NavigationLink("Research") { ResearchDesk() }
                ForEach(reports.filter { sourceSearch.isEmpty || $0.note.localizedCaseInsensitiveContains(sourceSearch) }) { record in
                    let links = Self.urls(record.note)
                    if !links.isEmpty {
                        NavigationLink(String(record.note.prefix(90))) {
                            EvidenceForm(report: record, urls: links)
                        }
                    }
                }
            }.id("Reports with links")
            Section("My assessments") {
                ForEach(records.filter { $0.category == "Evidence review" }) { row in
                    VStack(alignment: .leading) {
                        Text(row.created.formatted()).font(.caption)
                        Text(verbatim: row.note).textSelection(.enabled)
                    }
                }
            }.id("My assessments")
        }.pageIdentity("SourceReview").navigationTitle("Evidence review")
    }

    static func urls(_ text: String) -> [URL] {
        var seen = Set<URL>()
        return text.split(separator: "\n").compactMap { line in
            guard line.count < 2000, let url = URL(string: String(line)),
                  url.scheme == "https", let host = url.host, !host.isEmpty,
                  url.user == nil, url.password == nil, seen.insert(url).inserted else { return nil }
            return url
        }
    }
}

private struct EvidenceForm: View {
    let report: DailyRecord
    let urls: [URL]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var selected = Set<URL>()
    @State private var verdict = "Unverified"
    @State private var claim = ""
    @State private var error = ""
    private let labels = ["Unverified","Supported by reviewed sources","Conflicting sources"]

    var body: some View {
        CompassForm("EvidenceForm",["Sources I inspected", "My assessment"]) {
            if !urls.isEmpty {
                ProgressView(value:Double(selected.count),total:Double(urls.count)) {
                    Text("\(selected.count) of \(urls.count) sources inspected")
                }.padding().compassCard()
            }
            Text(verbatim: report.note).textSelection(.enabled)
            Section("Sources I inspected") {
                ForEach(urls, id: \.self) { url in
                    Link(url.absoluteString, destination: url)
                    Toggle(url.host ?? "Reviewed", isOn: Binding(get: { selected.contains(url) }, set: { on in
                        if on { selected.insert(url) } else { selected.remove(url) }
                    }))
                }
            }.id("Sources I inspected")
            Section("My assessment") {
                TextField("Claim", text: $claim, axis: .vertical)
                Picker("Verdict", selection: $verdict) {
                    ForEach(labels, id: \.self) { Text($0) }
                }
                let hosts = Set(selected.compactMap { $0.host?.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".")) })
                Text("\(hosts.count) hosts reviewed. Supported and conflicting assessments require at least two.")
                Button("Save assessment") {
                    let links = selected.map(\.absoluteString).sorted().joined(separator: "\n")
                    let text = "\(report.note.prefix(120))\n\(verdict)\n\(claim)\n\(links)"
                    context.insert(DailyRecord("Evidence review", text, 0))
                    do { try context.save(); dismiss() } catch { context.rollback(); self.error = error.localizedDescription }
                }
                .disabled(selected.isEmpty || selected.count > 20 || claim.count > 350 ||
                          claim.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || (verdict != labels[0] && hosts.count < 2))
                if !error.isEmpty { Text(error) }
            }.id("My assessment")
        }.pageIdentity("EvidenceForm").navigationTitle("Inspect sources")
    }
}

private struct DecisionReview: View {
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Query(sort: \CompassBill.due) private var bills: [CompassBill]
    @Query private var habits: [DailyHabit]
    @State private var balance = ""
    @State private var target = ""
    @State private var weekly = ""

    var body: some View {
        CompassForm("DecisionReview",["Review before spending", "Next 12 unfinished tasks", "Habit check-ins declining this week", "Savings target • USD"]) {
            Section("Review before spending") {
                let today = Calendar.current.startOfDay(for: Date())
                let due = bills.filter { !$0.paid && Calendar.current.startOfDay(for: $0.due) <= today }
                let unpaid = bills.filter { !$0.paid }.count
                if unpaid > 0 {
                    Gauge(value:Double(due.count),in:0...Double(unpaid)) {
                        Text("Due now among unpaid bills")
                    } currentValueLabel: { Text("\(due.count) of \(unpaid)") }.tint(.orange)
                }
                if due.isEmpty { Text("No recorded unpaid bills due through today.") }
                ForEach(due) { bill in
                    LabeledContent(bill.title, value: (Decimal(bill.cents) / 100).formatted(.currency(code: "USD")))
                }
                NavigationLink("Manage bills") { BillDesk() }
            }.id("Review before spending")
            Section("Next 12 unfinished tasks") {
                ForEach(tasks.filter { !$0.isComplete }.prefix(12)) { task in
                    let today = Calendar.current.isDateInToday(task.dueDate)
                    let state = today ? "Today" : task.dueDate < Date() ? "Overdue" : "Upcoming"
                    Text(task.title + "\n" + state + " · " + task.dueDate.formatted())
                }
                NavigationLink("Review progress and reschedule") { ProgressDesk() }
            }.id("Next 12 unfinished tasks")
            Section("Habit check-ins declining this week") {
                ForEach(habits) { habit in
                    let current = count(habit, offset: 0)
                    let prior = count(habit, offset: 7)
                    if current < prior { Text("\(habit.title) · \(prior) → \(current) recorded days") }
                }
                Text("Compares the last seven days with the preceding seven. Missing check-ins can affect this comparison.").font(.caption)
            }.id("Habit check-ins declining this week")
            Section("Savings target • USD") {
                TextField("Current savings", text: $balance).guideField("Current savings",empty:balance.isEmpty).keyboardType(.decimalPad)
                TextField("Target", text: $target).guideField("Target",empty:target.isEmpty).keyboardType(.decimalPad)
                TextField("Weekly contribution", text: $weekly).guideField("Weekly contribution",empty:weekly.isEmpty).keyboardType(.decimalPad)
                Text(projection)
                Text("Assumes constant contributions and no interest. No money moves.").font(.caption)
            }.id("Savings target • USD")
            NavigationLink("Record a decision") { DailyBook(category: "Decisions") }
        }.pageIdentity("DecisionReview").navigationTitle("Decision assistant")
    }

    private func count(_ habit: DailyHabit, offset: Int) -> Int {
        let keys = (offset..<(offset + 7)).compactMap {
            Calendar.current.date(byAdding: .day, value: -$0, to: Date())
        }.map(DailyHabit.key)
        return Set(habit.days).intersection(keys).count
    }

    private var projection: String {
        func cents(_ value: String) -> Int? {
            let text = value.replacingOccurrences(of: ",", with: ".")
            guard text.range(of: #"^[0-9]{1,9}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
                  let decimal = Decimal(string: text, locale: Locale(identifier: "en_US_POSIX")),
                  decimal <= 100_000_000 else { return nil }
            return NSDecimalNumber(decimal: decimal * 100).intValue
        }
        guard let saved = cents(balance), let goal = cents(target), goal > 0, let contribution = cents(weekly) else {
            return "Enter three amounts with a positive goal."
        }
        let gap = goal - saved
        if gap <= 0 { return "Target reached." }
        let remaining = (Decimal(gap) / 100).formatted(.currency(code: "USD"))
        return remaining + " remaining · " + (contribution > 0 ? "\((gap + contribution - 1) / contribution) weeks" : "No contribution scheduled")
    }
}
