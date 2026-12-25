import SwiftUI
import EventKit

struct CompassCalendarEvent: Identifiable {
    let id: String
    let title: String
    let start: Date
    let end: Date
    let allDay: Bool
    let calendarName: String
}

@MainActor
final class CompassCalendarReader: ObservableObject {
    @Published private(set) var events: [CompassCalendarEvent] = []
    @Published private(set) var status = "Calendar access has not been requested."
    @Published private(set) var authorized = false
    private let store = EKEventStore()

    func requestAccessAndLoad() async {
        do {
            authorized = try await store.requestFullAccessToEvents()
            guard authorized else {
                events = []
                status = "Calendar access was declined in iOS."
                return
            }
            refresh()
        } catch {
            authorized = false
            events = []
            status = "Calendar access is unavailable."
        }
    }

    func refresh() {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            authorized = false
            events = []
            status = "Grant full calendar access to read upcoming events."
            return
        }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: .now)
        guard let end = calendar.date(byAdding: .day, value: 30, to: start) else { return }
        let matches = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
        events = matches.sorted { $0.startDate < $1.startDate }.prefix(1000).compactMap { event in
            guard let start = event.startDate, let end = event.endDate else { return nil }
            return CompassCalendarEvent(
                id: (event.eventIdentifier ?? UUID().uuidString) + "|" + String(start.timeIntervalSince1970),
                title: String((event.title ?? "Untitled event").prefix(200)),
                start: start,
                end: end,
                allDay: event.isAllDay,
                calendarName: String(event.calendar.title.prefix(100))
            )
        }
        status = "Read-only calendar view. Next 30 days. \(events.count) events."
    }
}

struct CompassCalendarView: View {
    @StateObject private var reader = CompassCalendarReader()
    var body: some View {
        List {
            Section {
                Text(reader.status).font(.footnote).foregroundStyle(.secondary)
                Button {
                    Task { await reader.requestAccessAndLoad() }
                } label: {
                    Label("Allow and load calendar", systemImage: "calendar.badge.clock")
                }
                Button("Refresh events") { reader.refresh() }
                    .disabled(!reader.authorized)
            }
            Section("Upcoming events") {
                if reader.events.isEmpty {
                    ContentUnavailableView("No events loaded", systemImage: "calendar",
                                           description: Text("Grant permission or check your selected calendars in iOS."))
                } else {
                    ForEach(reader.events) { event in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(event.title).font(.headline)
                            Text(event.allDay ? event.start.formatted(date: .complete, time: .omitted) :
                                event.start.formatted(date: .abbreviated, time: .shortened) + " to " +
                                event.end.formatted(date: .omitted, time: .shortened))
                                .font(.subheadline).foregroundStyle(.secondary)
                            Text(event.calendarName).font(.caption).foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            Section {
                Text("Compass reads events only after you grant permission. This screen does not create, edit, delete or upload calendar events.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Calendar")
    }
}
