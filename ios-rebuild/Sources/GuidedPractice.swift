import SwiftUI
import SwiftData
import Charts

struct GuidedPractice: View {
    @Query(sort: \CompassGoal.createdAt, order: .reverse) private var goals: [CompassGoal]
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Query private var plans: [TaskPlan]
    @Environment(\.modelContext) private var db
    @State private var track = "Study"
    @State private var topic = ""
    @State private var start = Date().addingTimeInterval(3600)
    @State private var weeks = 2
    @AppStorage("saved.GuidedPractice.minutes") private var minutes = 20
    @State private var message = ""
    @State private var shift: CompassGoal?

    private let tracks = [
        "Study": ["Write what you recall before reading", "Practice one worked example", "Explain the topic without notes"],
        "Photography": ["Scout light and composition", "Shoot three framing variations", "Compare images and critique one detail"],
        "Faith": ["Choose a short reading and reflect", "Put one principle into practice", "Journal a question and a takeaway"],
        "Career": ["Identify one job requirement", "Build a short work sample", "Rehearse explaining the outcome"],
        "Technique": ["Choose a familiar drill and warm up", "Practice at comfortable effort", "Review technique and recovery with a coach"]
    ]
    private let prefix = "Guided practice • "
    private var title: String { track + " · " + topic.trimmingCharacters(in: .whitespacesAndNewlines) }

    private struct Session: Identifiable {
        var id: Int
        var due: Date
        var title: String
    }

    private var schedule: [Session] {
        guard let prompts = tracks[track] else { return [] }
        return (0..<(weeks * 3)).compactMap { i in
            let offset = (i / 3) * 7 + (i % 3) * 2
            guard let day = Calendar.current.date(byAdding: .day, value: offset, to: start) else { return nil }
            return Session(id: i, due: day, title: "\(title) · \(prompts[i % 3]) · \(minutes) min")
        }
    }

    var body: some View {
        CompassForm {
            if !message.isEmpty { Text(message) }
            Section("Three sessions a week") {
                Picker("Track", selection: $track) {
                    ForEach(tracks.keys.sorted(), id: \.self) { Text($0) }
                }
                TextField("Name your focus", text: $topic).guideField("Name your focus",empty:topic.isEmpty)
                DatePicker("First session", selection: $start, in: Date.now...)
                Stepper("\(weeks) weeks", value: $weeks, in: 1...8)
                Stepper("\(minutes) minutes per session", value: $minutes, in: 5...120, step: 5)
                let rows = schedule
                LabeledContent("Planned time",value:"\(rows.count * minutes) min")
                ScrollView(.horizontal) {
                    HStack {
                        ForEach(rows) { day in
                            Button {
                                start = day.due
                            } label: {
                                VStack {
                                    Text(day.due.formatted(.dateTime.weekday(.short)))
                                    Text(day.due.formatted(.dateTime.day().month(.abbreviated))).bold()
                                }.padding(10).compassCard(15)
                            }.accessibilityHint("Move the first session to this date")
                        }
                    }
                }.buttonStyle(.plain)
                DisclosureGroup("Preview \(rows.count) tasks") {
                    ForEach(rows) { row in Text(row.due.formatted() + "\n" + row.title) }
                }
                Button("Create goal and schedule sessions") { create(rows) }
                    .disabled(start < Date() || topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || rows.count != weeks * 3)
            }
            ForEach(goals.filter { $0.detail.hasPrefix(prefix) }) { goal in
                let rows = sessions(goal)
                let done = rows.filter(\.isComplete).count
                let open = rows.filter { !$0.isComplete }
                Section(goal.title) {
                    ProgressView("\(done) of \(rows.count) sessions complete", value: Double(done), total: Double(max(1, rows.count)))
                    if let first = open.first {
                        Text(first.title + "\n" + first.dueDate.formatted())
                        Button("Complete this session") {
                            do { try TaskProgress.toggle(first, context: db); message = "Session completed." }
                            catch { message = error.localizedDescription }
                        }
                        if first.dueDate < Date() {
                            Button("Move remaining sessions forward") { shift = goal }
                        }
                    }
                }
            }
        }.pageIdentity("GuidedPractice").navigationTitle("Guided programs").tint(Atlas.accent)
        .alert("Move first unfinished session to tomorrow and shift all later open sessions by the same number of days?", isPresented: Binding(get: { shift != nil }, set: { if !$0 { shift = nil } }), presenting: shift) { goal in
            Button("Reschedule") { move(goal) }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func sessions(_ goal: CompassGoal) -> [CompassTask] {
        let ids = Set(plans.filter { $0.goalID == goal.id }.map(\.taskID))
        return tasks.filter { ids.contains($0.id) }
    }

    private func create(_ rows: [Session]) {
        guard !goals.contains(where: { !$0.isComplete && $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame }) else {
            message = "An open goal already uses that name."; return
        }
        let goal = CompassGoal(title: title, detail: prefix + "\(weeks) weeks")
        db.insert(goal)
        for row in rows {
            let task = CompassTask(title: row.title, dueDate: row.due)
            db.insert(task)
            db.insert(TaskPlan(taskID: task.id, goal: goal.id))
        }
        save("Program saved in Goals and Tasks.")
    }

    private func move(_ goal: CompassGoal) {
        let rows = sessions(goal).filter { !$0.isComplete }
        let calendar = Calendar.current
        guard let first = rows.first, first.dueDate < Date(),
              let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: first.dueDate), to: calendar.startOfDay(for: Date())).day else { return }
        let dates = rows.compactMap { calendar.date(byAdding: .day, value: days + 1, to: $0.dueDate) }
        guard dates.count == rows.count else { message = "Could not calculate the new dates."; return }
        for (row, date) in zip(rows, dates) { row.dueDate = date; row.updatedAt = Date() }
        save("Open sessions rescheduled. Review your calendar for conflicts.")
    }

    private func save(_ text: String) {
        do { try db.save(); message = text }
        catch { db.rollback(); message = error.localizedDescription }
    }
}

struct PracticeLab: View {
    @Environment(\.modelContext) private var db
    @Query(sort: \LearningCard.due) private var cards: [LearningCard]
    @State private var input = ""
    @State private var message = ""
    @State private var drill: [LearningCard] = []
    @State private var revealed = false
    @State private var score = 0
    @State private var reviewed = 0

    private var batch: [[String]] {
        guard input.utf8.count <= 100_000 else { return [] }
        var seen = Set(cards.map { $0.question.lowercased() })
        return input.split(whereSeparator: { $0.isNewline }).compactMap { line in
            let pair = String(line).components(separatedBy: "\t").map { $0.trimmingCharacters(in: .whitespaces) }
            guard pair.count == 2, (1...250).contains(pair[0].count), (1...800).contains(pair[1].count),
                  seen.insert(pair[0].lowercased()).inserted else { return nil }
            return pair
        }
    }

    private var export: String {
        cards.map { card in
            [card.question, card.answer].map { field in
                let clean = field.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
                return clean.first.map { "=+-@".contains($0) } == true ? "'" + clean : clean
            }.joined(separator: "\t")
        }.joined(separator: "\n")
    }

    var body: some View {
        CompassForm("PracticeLab",["Next seven days", "Extra practice • missed cards", "Transfer questions and answers"]) {
            Section("Next seven days") {
                let cal = Calendar.current
                let today = cal.startOfDay(for: Date())
                let days = (0..<7).compactMap { cal.date(byAdding: .day, value: $0, to: today) }
                let counts = Dictionary(grouping: cards) { max(today, cal.startOfDay(for: $0.due)) }
                Chart(days, id: \.self) { day in
                    BarMark(x: .value("Due", day, unit: .day), y: .value("Cards", counts[day]?.count ?? 0)).foregroundStyle(Atlas.metal)
                }.frame(height: 130)
                Text("Today includes overdue cards. Future review results can change the schedule.").font(.caption)
            }.id("Next seven days")
            Section("Extra practice • missed cards") {
                if let card = drill.first {
                    Text(card.question).font(.headline).fridayLens()
                    if revealed {
                        Text(card.answer)
                        Button("Recalled") { mark(true) }
                        Button("Missed") { mark(false) }
                    } else { Button("Show answer") { revealed = true } }
                } else {
                    Button("Practice up to 10 previously missed cards") {
                        score = 0; reviewed = 0
                        drill = Array(cards.filter { $0.attempts > $0.remembered }.shuffled().prefix(10))
                        message = drill.isEmpty ? "No missed cards yet." : ""
                    }
                }
                Text("\(score) recalled out of \(reviewed) reviewed. Extra drills leave the due dates unchanged.").font(.caption)
            }.id("Extra practice • missed cards")
            Section("Transfer questions and answers") {
                TextField("Paste one tab-separated pair per line", text: $input, axis: .vertical).lineLimit(3...7)
                let pairs = batch
                DisclosureGroup("Preview \(pairs.count) new cards") {
                    ForEach(pairs.indices.prefix(100), id: \.self) { i in Text(pairs[i].joined(separator: " → ")) }
                }
                Text("Paste up to 100 KB. Duplicate questions and invalid rows are skipped. Import up to 100 cards at once.").font(.caption)
                Button("Import previewed cards") {
                    for pair in pairs { db.insert(LearningCard(question: pair[0], answer: pair[1])) }
                    do { try db.save(); input = ""; message = "Imported \(pairs.count) cards." }
                    catch { db.rollback(); message = error.localizedDescription }
                }.disabled(pairs.isEmpty || pairs.count > 100)
                if !cards.isEmpty { ShareLink(item: export) { Text("Share tab-separated deck text") } }
            }.id("Transfer questions and answers")
            if !message.isEmpty { Text(message) }
        }.pageIdentity("PracticeLab").navigationTitle("Practice lab").tint(Atlas.accent)
    }

    private func mark(_ success: Bool) {
        guard !drill.isEmpty else { return }
        if success { score += 1 }
        reviewed += 1
        drill.removeFirst()
        revealed = false
    }
}
