import SwiftData
import SwiftUI

@Model final class CompassRoutine {
    var id: UUID
    var title: String
    var steps: [String]
    var next: Date
    var interval: Int
    var paused: Bool
    var history: [Date]

    init(title: String, steps: [String], next: Date, interval: Int) {
        id = UUID()
        self.title = title
        self.steps = steps
        self.next = next
        self.interval = interval
        paused = false
        history = []
    }

    @MainActor static func process(_ container: ModelContainer, now: Date = .now) throws {
        let db = ModelContext(container)
        db.autosaveEnabled = false
        let due = try db.fetch(FetchDescriptor<CompassRoutine>(predicate: #Predicate { !$0.paused && $0.next <= now }))
        for routine in due {
            var previous: UUID?
            for (offset,title) in routine.steps.enumerated() {
                let task = CompassTask(title: title, dueDate: now.addingTimeInterval(Double(offset + 1) * 900))
                let link = TaskPlan(taskID: task.id)
                link.prerequisiteID = previous
                db.insert(task)
                db.insert(link)
                previous = task.id
            }
            routine.history = Array((routine.history + [now]).suffix(30))
            if routine.interval == 0 { routine.paused = true }
            else { routine.next = try TaskProgress.nextDue(from:routine.next,every:routine.interval,now:now) }
        }
        if !due.isEmpty { try db.save() }
    }
}

struct RoutineDesk: View {
    @Environment(\.modelContext) private var db
    @Query(sort: \CompassRoutine.next) private var routines: [CompassRoutine]
    @State private var title = ""
    @State private var steps = ""
    @State private var next = Date()
    @State private var interval = 1
    @State private var confirm = false
    @State private var message = ""
    private var items: [String] {
        steps.split(whereSeparator: { $0.isNewline }).map { $0.trimmingCharacters(in:.whitespaces) }.filter { !$0.isEmpty }
    }
    var body: some View {
        Form {
            Section("Create an ordered task list") {
                Menu("Use a template") {
                    Button("Morning") { title = "Morning"; steps = "Review today’s events\nChoose one priority\nBlock focus time" }
                    Button("Weekly review") { title = "Weekly review"; interval = 7; steps = "Review open tasks\nCheck upcoming bills\nPlan next week" }
                    Button("Photo shoot") { title = "Shoot"; interval = 0; steps = "Confirm shot list\nCheck gear\nBack up originals\nReview selects" }
                }
                TextField("Routine name",text:$title)
                TextField("One task per line",text:$steps,axis:.vertical).lineLimit(3...10)
                DatePicker("Start",selection:$next)
                Picker("Repeat",selection:$interval) {
                    Text("Once").tag(0)
                    Text("Daily").tag(1)
                    Text("Weekly").tag(7)
                }
                Text("While Compass is unlocked, a due routine creates up to 12 linked tasks at 15-minute intervals. Missed runs combine into one. Deleting the routine leaves existing tasks intact.").font(.caption)
                Button("Review \(items.count) tasks") { confirm = true }
                    .disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || !(1...12).contains(items.count))
            }
            if !message.isEmpty { Text(message) }
            ForEach(routines) { routine in
                Section(routine.title) {
                    Text(routine.steps.joined(separator:" → "))
                    Text(routine.paused ? "Paused" : "Next · " + routine.next.formatted()).font(.caption)
                    DisclosureGroup("Recent runs · \(routine.history.count)") {
                        ForEach(routine.history.reversed(),id:\.self) { time in Text(time.formatted()) }
                    }
                    Button(routine.paused ? "Resume" : "Pause") { routine.paused.toggle(); save() }
                    Button("Remove routine",role:.destructive) { db.delete(routine); save() }
                }
            }
        }.navigationTitle("Routines")
        .confirmationDialog("Schedule “\(title)” starting \(next.formatted())?",isPresented:$confirm,titleVisibility:.visible) {
            Button("Create routine") {
                db.insert(CompassRoutine(title:title,steps:items,next:next,interval:interval))
                if save() { title = ""; steps = "" }
            }
        } message: { Text(items.joined(separator:" → ")) }
    }
    @discardableResult private func save() -> Bool {
        do { try db.save() } catch { db.rollback(); message = error.localizedDescription; return false }
        do { try CompassRoutine.process(db.container); message = "" }
        catch { message = "Saved. Processing will retry. " + error.localizedDescription }
        return true
    }
}
