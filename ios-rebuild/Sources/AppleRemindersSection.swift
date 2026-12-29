import SwiftUI

struct AppleRemindersSection: View {
    @StateObject private var calendar = CompassCalendar()
    @State private var entries: [CompassCalendar.Reminder] = []
    @State private var title = ""
    @State private var due = Date().addingTimeInterval(3600)
    @State private var busy = false
    @State private var message = ""

    var body: some View {
        Section("Apple Reminders") {
            TextField("New Apple reminder", text: $title).guideField("New Apple reminder",empty:title.isEmpty)
            DatePicker("Due", selection: $due, in: Date.now...)
            Button("Save in default list with alert") {
                perform {
                    try await calendar.saveReminder(title: title, due: due)
                    title = ""
                    return "Saved to Apple Reminders."
                }
            }.disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            Button("Load next seven days") { perform { "" } }
            if busy { ProgressView() }
            if !message.isEmpty { Text(message).font(.caption) }
            ForEach(entries) { entry in
                VStack(alignment: .leading) {
                    Text(entry.display)
                    Button("Mark complete") {
                        perform {
                            try await calendar.completeReminder(id: entry.id)
                            return "Completed in Apple Reminders."
                        }
                    }.buttonStyle(.borderless)
                }
            }
        }.disabled(busy)
    }

    private func perform(_ change: @escaping @MainActor () async throws -> String) {
        guard !busy, let interval = AgendaPeriod.week.interval() else { return }
        busy = true
        Task { @MainActor in
            defer { busy = false }
            entries = []
            message = ""
            do {
                let result = try await change()
                message = result
                entries = try await calendar.reminders(in: interval)
                message = result + " \(entries.count) open reminders due in the next seven days."
            } catch {
                message += " " + error.localizedDescription
            }
        }
    }
}
