import SwiftUI
import SwiftData
import EventKit

struct MailFollowUp: View {
    let subject: String
    let contents: String
    @Environment(\.modelContext) private var context
    @StateObject private var calendar = CompassCalendar()
    @State private var title = ""
    @State private var date = Date().addingTimeInterval(86400)
    @State private var minutes = 30
    @State private var status = ""
    @State private var detected = [Date]()
    @State private var edit: CalendarEditor.Selection?
    @State private var busy = false

    var body: some View {
        Form {
            Section("On-device review") {
                Text(String(contents.prefix(500))).textSelection(.enabled)
                if detected.isEmpty { Text("No upcoming dates detected. Set a date below.").font(.caption) }
                ForEach(detected, id: \.self) { value in
                    Button("Use " + value.formatted()) { date = value }
                }
            }
            Section {
                TextField("Follow-up title", text: $title)
                DatePicker("When", selection: $date, in: Date.now...)
                Button("Save follow-up in Compass Tasks") { saveTask() }
                Stepper("Event • \(minutes) min", value: $minutes, in: 15...240, step: 15)
                Button("Review in Apple Calendar") { Task { await reviewEvent() } }
            } footer: {
                Text("Check the inferred date, time zone and title. Only the title and timing are used. Your chosen calendar may be shared.")
            }
            .disabled(busy || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || date <= Date())
            if !status.isEmpty { Text(status) }
        }
        .navigationTitle("Follow up")
        .task {
            if title.isEmpty { title = "Follow up • " + String(subject.prefix(130)) }
            let text = String(contents.prefix(12000))
            let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue)
            let results = detector?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []
            detected = Array(Set(results.compactMap(\.date).filter { $0 > .now })).sorted().prefix(6).map { $0 }
        }
        .sheet(item: $edit) { item in
            CalendarEditor(selection: item, store: calendar.store) { edit = nil }
        }
    }

    private func saveTask() {
        let store = ModelContext(context.container)
        let name = title
        let due = date
        do {
            let matches = FetchDescriptor<CompassTask>(predicate: #Predicate { $0.title == name && $0.dueDate == due })
            guard try store.fetchCount(matches) == 0 else { status = "This follow-up is already in Tasks."; return }
            store.insert(CompassTask(title: name, dueDate: due))
            try store.save()
            status = "Saved in Tasks."
        } catch { status = error.localizedDescription }
    }

    private func reviewEvent() async {
        busy = true
        defer { busy = false }
        do {
            let interval = DateInterval(start: date, duration: TimeInterval(minutes * 60))
            let overlap = try await calendar.events(in: interval)
            guard !overlap.contains(where: { $0.availability != .free }) else { status = "A busy event overlaps this time."; return }
            guard let target = calendar.store.defaultCalendarForNewEvents else { status = "Choose a default calendar first."; return }
            let event = EKEvent(eventStore: calendar.store)
            event.calendar = target
            event.title = title
            event.startDate = date
            event.endDate = interval.end
            status = ""
            edit = CalendarEditor.Selection(event: event)
        } catch { status = error.localizedDescription }
    }
}
