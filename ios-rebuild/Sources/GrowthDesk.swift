import SwiftUI
import SwiftData

/// Uses the same XP rules as the original web skill tree.
struct GrowthDesk: View {
    static let areas = ["Discipline","Finance","Fitness","Learning","Faith","Relationships","Career","Recovery"]
    private let symbols = ["checkmark.seal","banknote","figure.run","book","sunrise","person.2","briefcase","moon.stars"]
    @Query private var tasks: [CompassTask]
    @Query(sort: \DailyHabit.title) private var habits: [DailyHabit]
    @Environment(\.modelContext) private var db
    @State private var error = ""
    private var completed: Int { tasks.filter(\.isComplete).count }
    private var days: Int { habits.reduce(0) { $0 + Set($1.days).count } }
    private var xp: Int { completed * 25 + days * 10 }

    var body: some View {
        CompassList("GrowthDesk",["Skill tree", "Today's challenges", "Achievements"]) {
            HStack(spacing: 22) {
                LevelDial(level: 1 + xp / 250, fraction: Double(xp % 250) / 250)
                    .frame(width: 110, height: 110)
                VStack(alignment: .leading, spacing: 5) {
                    Text("\(xp) XP").font(.largeTitle.bold()).foregroundStyle(Atlas.metal).fridayLens()
                    Text("\(250 - xp % 250) XP to next level")
                    Text("\(completed) tasks • \(days) habit days").foregroundStyle(.secondary).fridayLens()
                }.font(.caption)
            }.padding(.vertical, 14).listRowBackground(CompassPane().fridayLens())
            NavigationLink("Guided programs") { GuidedPractice() }
            Section("Skill tree") {
                Text("Each completed task earns 25 XP. Each habit check-in earns 10 XP and advances its branch. Ten check-ins unlock a branch level.")
                    .font(.footnote).foregroundStyle(.secondary)
                ForEach(Self.areas.indices, id: \.self) { i in
                    let branch = Self.areas[i]
                    let matches = habits.filter { $0.area == branch }
                    let count = matches.reduce(0) { $0 + Set($1.days).count }
                    DisclosureGroup {
                        if matches.isEmpty { Text("Assign a habit to this branch in Progress.").font(.caption) }
                        ForEach(matches) { habit in
                            HStack {
                                Text(habit.title)
                                Spacer()
                                Text("\(Set(habit.days).count) days").foregroundStyle(.secondary).fridayLens()
                            }
                        }
                    } label: {
                        HStack(spacing: 14) {
                            Image(systemName: symbols[i]).frame(width: 26).foregroundStyle(Atlas.accent)
                            VStack(alignment: .leading) {
                                HStack {
                                    Text(branch).font(.headline).fridayLens()
                                    Spacer()
                                    Text("LV \(1 + count / 10)").font(.caption.monospacedDigit()).fridayLens()
                                }
                                HStack(spacing: 3) {
                                    ForEach(0..<10, id: \.self) { step in
                                        Capsule().fill(step < count % 10 ? Atlas.accent : Color.primary.opacity(0.14)).frame(height: 4)
                                    }
                                }.accessibilityLabel("\(count % 10) of 10 check-ins")
                            }
                        }.padding(.vertical, 6)
                    }
                }
            }.id("Skill tree")
            Section("Today's challenges") {
                if !error.isEmpty { Text(error).foregroundStyle(.red) }
                ForEach(habits) { habit in
                    let key = DailyHabit.key(Date())
                    let done = habit.days.contains(key)
                    Button {
                        let today = DailyHabit.key(Date())
                        guard !habit.days.contains(today) else { return }
                        habit.days.append(today)
                        do { try db.save(); error = "" } catch { db.rollback(); self.error = error.localizedDescription }
                    } label: {
                        LabeledContent(habit.title, value: done ? "Checked in" : "+10 XP")
                    }.disabled(done)
                }
                NavigationLink("Habits and priorities") { ProgressDesk() }
                NavigationLink("Goals and checkpoints") { GoalDesk() }
                NavigationLink("Practice recall") { PracticeDesk() }
            }.id("Today's challenges")
            Section("Achievements") {
                achievement("First step", completed >= 1)
                achievement("Century", completed >= 100)
                achievement("A week of practice", habits.contains { $0.streak(asOf: Date()) >= 7 })
                achievement("All-rounder", Set(habits.filter { !$0.days.isEmpty }.map(\.area)).count == Self.areas.count)
            }.id("Achievements")
        }.pageIdentity("GrowthDesk").navigationTitle("Growth").tint(Atlas.accent)
    }

    private func achievement(_ title: String, _ unlocked: Bool) -> some View {
        Label(title, systemImage: unlocked ? "medal.fill" : "lock")
            .foregroundStyle(unlocked ? Atlas.accent : Color.secondary)
            .accessibilityValue(unlocked ? "Earned" : "Locked")
    }
}

struct LevelDial: View {
    let level: Int
    let fraction: Double
    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.12), lineWidth: 7)
            Circle().trim(from: 0, to: CGFloat(min(1, max(0, fraction))))
                .stroke(Atlas.metal, style: StrokeStyle(lineWidth: 7, lineCap: .round))
                .rotationEffect(.degrees(-90)).shadow(color: Atlas.accent.opacity(0.5), radius: 6)
            ForEach(0..<20, id: \.self) { index in
                VStack { Rectangle().fill(Atlas.accent.opacity(0.5)).frame(width: 1, height: 4); Spacer() }
                    .padding(8).rotationEffect(.degrees(Double(index) * 18))
            }.accessibilityHidden(true)
            VStack(spacing: 0) {
                Text("LEVEL").font(.caption2).tracking(2)
                Text(level.formatted()).font(.title.bold()).foregroundStyle(Atlas.metal)
            }
        }.accessibilityElement(children: .combine)
    }
}

@Model final class LearningCard {
    var question: String
    var answer: String
    var due: Date
    var stage: Int
    var attempts: Int
    var remembered: Int

    init(question: String, answer: String) {
        self.question = question
        self.answer = answer
        due = Date()
        stage = 0
        attempts = 0
        remembered = 0
    }
}

struct PracticeDesk: View {
    @Query(sort: \LearningCard.due) private var cards: [LearningCard]
    @Query(sort: \DailyRecord.created, order: .reverse) private var records: [DailyRecord]
    @Environment(\.modelContext) private var db
    @State private var revealed: PersistentIdentifier?
    @State private var question = ""
    @State private var answer = ""
    @State private var subject = ""
    @State private var reflection = ""
    @State private var next = ""
    @AppStorage("saved.GrowthDesk.minutes") private var minutes = 20
    @AppStorage("saved.GrowthDesk.mode") private var mode = "Learning"
    @State private var status = ""
    @State private var removing: LearningCard?
    private var clean: CharacterSet { .whitespacesAndNewlines }

    var body: some View {
        CompassForm("PracticeDesk",["Spaced recall", "Build a practice", "Card library"]) {
            if !status.isEmpty { Text(status) }
            NavigationLink("Practice lab and deck transfer") { PracticeLab() }
            Section("Spaced recall") {
                let due = cards.filter { $0.due <= Date() }
                Text("\(due.count) due · \(cards.count) cards · \(cards.reduce(0) { $0 + $1.attempts }) reviews").font(.caption)
                if let card = due.first {
                    Text(card.question).font(.title2.weight(.medium)).padding(.vertical).fridayLens()
                    if revealed == card.persistentModelID {
                        Text(card.answer).foregroundStyle(Atlas.accent).fridayLens()
                        Button("I remembered") { grade(card, success: true) }
                        Button("Review tomorrow") { grade(card, success: false) }
                    } else { Button("Reveal answer") { revealed = card.persistentModelID } }
                } else if let upcoming = cards.first {
                    Text("Next review " + upcoming.due.formatted(date: .abbreviated, time: .omitted))
                }
                DisclosureGroup("New card") {
                    TextField("Question", text: $question, axis: .vertical)
                    TextField("Answer", text: $answer, axis: .vertical)
                    Button("Save recall card") {
                        db.insert(LearningCard(question: question.trimmingCharacters(in: clean), answer: answer.trimmingCharacters(in: clean)))
                        if save("Card added.") { question = ""; answer = "" }
                    }.disabled(question.trimmingCharacters(in: clean).isEmpty || answer.trimmingCharacters(in: clean).isEmpty || question.count > 250 || answer.count > 800)
                }
            }.id("Spaced recall")
            Section("Build a practice") {
                Picker("Focus", selection: $mode) {
                    ForEach(["Learning","Career","Faith"], id: \.self) { Text($0) }
                }.pickerStyle(.segmented)
                TextField(mode == "Faith" ? "Reading or theme" : "Subject", text: $subject)
                Stepper("\(minutes) minutes", value: $minutes, in: 1...720)
                TextField("What stood out?", text: $reflection, axis: .vertical)
                TextField("Optional next task for tomorrow", text: $next).guideField("Optional next task for tomorrow",empty:next.isEmpty)
                Button("Save session") {
                    let category = mode == "Faith" ? "Faith" : "Learning (min)"
                    let note = "\(mode) · \(subject) · \(minutes) min\n\(reflection)"
                    db.insert(DailyRecord(category, note, mode == "Faith" ? 0 : minutes))
                    let task = next.trimmingCharacters(in: clean)
                    if !task.isEmpty, let due = Calendar.current.date(byAdding: .day, value: 1, to: Date()) {
                        db.insert(CompassTask(title: task, dueDate: due))
                    }
                    if save("Saved to Daily log.") { subject = ""; reflection = ""; next = "" }
                }.disabled(subject.trimmingCharacters(in: clean).isEmpty || reflection.trimmingCharacters(in: clean).isEmpty)
                ForEach(records.filter { ["Faith","Learning (min)"].contains($0.category) }.prefix(5)) { row in
                    Text(row.note).font(.callout)
                }
            }.id("Build a practice")
            Section("Card library") {
                ForEach(cards) { card in
                    VStack(alignment: .leading) {
                        Text(card.question)
                        Text("\(card.remembered)/\(card.attempts) recalled · " + card.due.formatted(date: .abbreviated, time: .omitted)).font(.caption).fridayLens()
                    }.swipeActions { Button("Remove", role: .destructive) { removing = card } }
                }
            }.id("Card library")
        }.pageIdentity("PracticeDesk").navigationTitle("Practice").tint(Atlas.accent)
        .alert("Delete this card?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { card in
            Button("Delete", role: .destructive) { db.delete(card); _ = save("Card deleted.") }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func grade(_ card: LearningCard, success: Bool) {
        guard card.due <= Date(), card.persistentModelID == revealed else { return }
        let stage = success ? min(card.stage + 1, 4) : 0
        let calendar = Calendar.current
        guard let next = calendar.date(byAdding: .day, value: [1,3,7,14,30][stage], to: calendar.startOfDay(for: Date())) else { return }
        card.attempts += 1
        if success { card.remembered += 1 }
        card.stage = stage
        card.due = next
        if save("Next review " + next.formatted(date: .abbreviated, time: .omitted)) { revealed = nil }
    }

    private func save(_ message: String) -> Bool {
        do { try db.save(); status = message; return true }
        catch { db.rollback(); status = error.localizedDescription; return false }
    }
}
