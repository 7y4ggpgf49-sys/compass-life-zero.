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

    func requestAccessAndLoad(days: Int = 30) async {
        do {
            authorized = try await store.requestFullAccessToEvents()
            guard authorized else {
                events = []
                status = "Calendar access was declined in iOS."
                return
            }
            refresh(days: days)
        } catch {
            authorized = false
            events = []
            status = "Calendar access is unavailable."
        }
    }

    func refresh(days: Int = 30) {
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else {
            authorized = false
            events = []
            status = "Grant full calendar access to read and create events."
            return
        }
        authorized = true
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: .now)
        guard let end = calendar.date(byAdding: .day, value: min(max(days, 1), 365), to: start) else { return }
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
        status = "Calendar access active. Next \(days) days. \(events.count) events."
    }

    func createEvent(title: String, start: Date, end: Date, notes: String) -> Bool {
        guard authorized,
              EKEventStore.authorizationStatus(for: .event) == .fullAccess,
              end > start,
              !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              let calendar = store.defaultCalendarForNewEvents else {
            status = "Unable to create event. Check calendar permission and default calendar."
            return false
        }
        let event = EKEvent(eventStore: store)
        event.title = String(title.trimmingCharacters(in: .whitespacesAndNewlines).prefix(200))
        event.startDate = start
        event.endDate = end
        event.notes = String(notes.prefix(2000))
        event.calendar = calendar
        do {
            try store.save(event, span: .thisEvent, commit: true)
            refresh()
            status = "Event saved to \(calendar.title)."
            return true
        } catch {
            status = "Calendar could not save the event."
            return false
        }
    }
}

struct CompassCalendarView: View {
    @StateObject private var reader = CompassCalendarReader()
    @State private var eventTitle = ""
    @State private var eventNotes = ""
    @State private var eventStart = Calendar.current.date(byAdding: .hour, value: 1, to: .now) ?? .now
    @State private var eventEnd = Calendar.current.date(byAdding: .hour, value: 2, to: .now) ?? .now
    @State private var showSaved = false
    @State private var searchText = ""
    @State private var rangeDays = 30
    @State private var selectedCalendar = "All calendars"
    @State private var todayOnly = false
    @State private var hideAllDay = false
    @State private var newestFirst = false

    private var calendarNames: [String] {
        ["All calendars"] + Array(Set(reader.events.map(\\.calendarName))).sorted()
    }

    private var visibleEvents: [CompassCalendarEvent] {
        var result = reader.events
        if todayOnly {
            result = result.filter { Calendar.current.isDateInToday($0.start) }
        }
        if selectedCalendar != "All calendars" {
            result = result.filter { $0.calendarName == selectedCalendar }
        }
        if hideAllDay {
            result = result.filter { !$0.allDay }
        }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        if !query.isEmpty {
            result = result.filter {
                $0.title.localizedCaseInsensitiveContains(query) ||
                $0.calendarName.localizedCaseInsensitiveContains(query)
            }
        }
        return newestFirst ? result.sorted { $0.start > $1.start } : result.sorted { $0.start < $1.start }
    }

    var body: some View {
        List {
            Section {
                Text(reader.status).font(.footnote).foregroundStyle(.secondary)
                Button {
                    Task { await reader.requestAccessAndLoad(days: rangeDays) }
                } label: {
                    Label("Allow and load calendar", systemImage: "calendar.badge.clock")
                }
                Button("Refresh events") { reader.refresh(days: rangeDays) }.disabled(!reader.authorized)
                if reader.authorized {
                    Picker("Date range", selection: $rangeDays) {
                        Text("7 days").tag(7)
                        Text("30 days").tag(30)
                        Text("90 days").tag(90)
                    }
                    .pickerStyle(.segmented)
                }
            }
            if reader.authorized {
                Section("Create calendar event") {
                    TextField("Event title", text: $eventTitle)
                    DatePicker("Starts", selection: $eventStart)
                    DatePicker("Ends", selection: $eventEnd, in: eventStart...)
                    TextField("Notes (optional)", text: $eventNotes, axis: .vertical).lineLimit(2...4)
                    Button("Save event to default calendar") {
                        showSaved = reader.createEvent(
                            title: eventTitle,
                            start: eventStart,
                            end: eventEnd,
                            notes: eventNotes
                        )
                        if showSaved {
                            eventTitle = ""
                            eventNotes = ""
                        }
                    }
                    .disabled(eventTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || eventEnd <= eventStart)
                }
            }
            Section {
                TextField("Search events or calendars", text: $searchText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Picker("Calendar", selection: $selectedCalendar) {
                    ForEach(calendarNames, id: \\.self) { Text($0).tag($0) }
                }
                Toggle("Today only", isOn: $todayOnly)
                Toggle("Hide all-day events", isOn: $hideAllDay)
                Toggle("Newest first", isOn: $newestFirst)
                LabeledContent("Showing", value: "\(visibleEvents.count) of \(reader.events.count)")
            } header: {
                Text("Find events")
            }
            Section("Upcoming events") {
                if visibleEvents.isEmpty {
                    ContentUnavailableView("No matching events", systemImage: "calendar",
                        description: Text("Try a wider date range or clear your filters."))
                } else {
                    ForEach(visibleEvents) { event in
                        VStack(alignment: .leading, spacing: 5) {
                            Text(event.title).font(.headline)
                            Text(event.allDay ? event.start.formatted(date: .complete, time: .omitted) :
                                event.start.formatted(date: .abbreviated, time: .shortened) + " to " +
                                event.end.formatted(date: .omitted, time: .shortened))
                                .font(.subheadline).foregroundStyle(.secondary)
                            HStack {
                                Text(event.calendarName).font(.caption).foregroundStyle(.tertiary)
                                if event.allDay {
                                    Text("All day").font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(.quaternary, in: Capsule())
                                }
                            }
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            Section {
                Text("Compass reads events in the selected date range and creates new events only when you tap Save. Search and filters stay on this screen. Event creation uses your default calendar. Existing events are not edited or deleted.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Calendar")
        .onChange(of: rangeDays) { _, newValue in
            if reader.authorized { reader.refresh(days: newValue) }
        }
        .onChange(of: calendarNames) { _, names in
            if !names.contains(selectedCalendar) { selectedCalendar = "All calendars" }
        }
        .alert("Calendar event", isPresented: $showSaved) {
            Button("OK", role: .cancel) { }
        } message: {
            Text(reader.status)
        }
    }
}
