import SwiftUI
import SwiftData
import EventKit

private struct CombinedEntry: Identifiable {
    let id = UUID()
    let title: String
    let span: DateInterval
    let source: String
    let apple: EKEvent?
    var mirrored = false
    var busy: Bool

    var label: String { span.start.formatted() + " – " + span.end.formatted() }
    func overlaps(_ other: DateInterval) -> Bool {
        span.start < other.end && span.end > other.start
    }
}

private struct WorkingWindow: Equatable {
    var day = Date()
    var days = 3
    var open = 9
    var close = 17
    var minutes = 30
    var gap = 10
    var weekdaysOnly = false

    func range(calendar: Calendar) -> DateInterval? {
        let first = calendar.startOfDay(for: day)
        guard let last = calendar.date(byAdding: .day, value: days, to: first) else { return nil }
        return DateInterval(start: first, end: last)
    }

    // Merge overlapping busy intervals once. Emit at most two nonoverlapping
    // options per morning and afternoon, on quarter-hour boundaries.
    func openings(in entries: [CombinedEntry], calendar: Calendar, now: Date) -> [DateInterval] {
        guard let period = range(calendar: calendar) else { return [] }
        let padding = TimeInterval(gap * 60)
        let length = TimeInterval(minutes * 60)
        var merged: [DateInterval] = []
        for event in entries where event.busy {
            let from = event.span.start.addingTimeInterval(-padding)
            let to = event.span.end.addingTimeInterval(padding)
            if let last = merged.last, last.end >= from {
                merged[merged.count - 1] = DateInterval(start: last.start, end: max(last.end, to))
            } else { merged.append(DateInterval(start: from, end: to)) }
        }
        var results: [DateInterval] = []
        var index = 0
        for n in 0..<days {
            guard let date = calendar.date(byAdding: .day, value: n, to: period.start),
                  !weekdaysOnly || !calendar.isDateInWeekend(date),
                  let begin = calendar.date(bySettingHour: open, minute: 0, second: 0, of: date),
                  let end = calendar.date(bySettingHour: close, minute: 0, second: 0, of: date) else { continue }
            var cursor = begin
            var morning = 0, afternoon = 0
            while cursor.addingTimeInterval(length) <= end {
                let from = cursor
                cursor = cursor.addingTimeInterval(900)
                if from < now.addingTimeInterval(300) { continue }
                while index < merged.count && merged[index].end <= from { index += 1 }
                let finish = from.addingTimeInterval(length)
                if index < merged.count && merged[index].start < finish { continue }
                if calendar.component(.hour, from: from) < 12 {
                    guard morning < 2 else { continue }
                    morning += 1
                } else {
                    guard afternoon < 2 else { break }
                    afternoon += 1
                }
                results.append(DateInterval(start: from, end: finish))
                cursor = finish.addingTimeInterval(ceil(padding / 900) * 900)
            }
        }
        return results
    }
}

struct CombinedPlanner: View {
    @EnvironmentObject private var api: CompassBackend
    @StateObject private var apple = CompassCalendar()
    @State private var window = WorkingWindow()
    @State private var entries = [CombinedEntry]()
    @State private var loaded = false
    @State private var status = ""
    @State private var busy = false
    @State private var editing: CalendarEditor.Selection?
    @State private var title = ""
    @State private var view = 0
    @State private var zone = TimeZone.current.identifier

    var body: some View {
        CompassForm {
            Section {
                DatePicker("From", selection: $window.day, in: Calendar.current.startOfDay(for: Date())...Date().addingTimeInterval(80 * 86400), displayedComponents: .date)
                Picker("Days", selection: $window.days) {
                    ForEach([1, 3, 7], id: \.self) { value in Text(String(value)).tag(value) }
                }.pickerStyle(.segmented)
                Button("Compare Apple and Google") { Task { await refresh() } }
                if busy { ProgressView() }
                if !status.isEmpty { Text(status).font(.callout) }
            } footer: {
                Text("Reads authorized Apple calendars and the linked Google calendar. Includes Google all-day dates and skips free events when finding conflicts. Apple records are compared locally. Times use " + zone + ".")
            }
            if loaded {
                Picker("View", selection: $view) {
                    Text("Agenda").tag(0)
                    Text("Conflicts").tag(1)
                    Text("Free time").tag(2)
                }.pickerStyle(.segmented)
                switch view {
                case 1: conflicts
                case 2: availability
                default: agenda
                }
            }
        }
        .disabled(busy)
        .pageIdentity("CombinedPlanner").navigationTitle("Compare calendars")
        .onChange(of: window.day) { _, _ in invalidate() }
        .onChange(of: window.days) { _, _ in invalidate() }
        .onChange(of: api.baseURL) { _, _ in invalidate() }
        .orbitSheet(item: $editing, onDismiss: { Task { await refresh() } }) { choice in
            CalendarEditor(selection: choice, store: apple.store) { editing = nil }
        }
    }

    private var agenda: some View {
        Section("Unified agenda • \(entries.filter(\.mirrored).count) possible mirrors") {
            if entries.isEmpty { Text("No events returned in this period.") }
            ForEach(entries) { item in
                DisclosureGroup(item.title) {
                    Text(item.label).fridayLens(.deadline)
                    Text(item.source + (item.mirrored ? " • matching Google title and time" : "") + (item.busy ? " • busy" : " • free"))
                    actions(item)
                }
            }
        }
    }

    private func actions(_ item: CombinedEntry) -> some View {
        VStack(alignment: .leading) {
            NavigationLink("Prepare or follow up") { CalendarFollowUp(event: item) }
            if let event = item.apple, event.calendar?.allowsContentModifications == true {
                Button("Review in Apple Calendar") { editing = CalendarEditor.Selection(event: event) }
                    .buttonStyle(.borderless)
            }
        }
    }

    private struct Collision: Identifiable {
        let id = UUID()
        let a: CombinedEntry
        let b: CombinedEntry
    }

    private var collisions: [Collision] {
        var found = [Collision]()
        for (i, a) in entries.enumerated() where a.busy {
            for b in entries.dropFirst(i + 1) {
                if b.span.start >= a.span.end { break }
                if b.busy {
                    found.append(Collision(a: a, b: b))
                    if found.count == 50 { return found }
                }
            }
        }
        return found
    }

    private var conflicts: some View {
        let matches = collisions
        return Section("Overlapping busy events • first 50") {
            if matches.isEmpty { Text("No busy overlaps found in returned events.") }
            ForEach(matches) { pair in
                DisclosureGroup(pair.a.title + " / " + pair.b.title) {
                    let start = max(pair.a.span.start, pair.b.span.start)
                    let end = min(pair.a.span.end, pair.b.span.end)
                    Text("Overlap • \(Int(ceil(end.timeIntervalSince(start) / 60))) min").fridayLens()
                    ForEach([pair.a, pair.b]) { item in
                        Text(item.source + " • " + item.title).bold().fridayLens()
                        Text(item.label).font(.caption).fridayLens()
                        actions(item)
                        if let event = item.apple, !event.isAllDay, !item.mirrored,
                           !event.hasRecurrenceRules, event.calendar?.allowsContentModifications == true {
                            moves(item)
                        }
                    }
                    Button("Find alternatives") { view = 2 }.buttonStyle(.borderless)
                }
            }
        }
    }

    private func moves(_ item: CombinedEntry) -> some View {
        var search = window
        search.minutes = max(1,Int(ceil(item.span.duration/60)))
        let slots = search.openings(in:entries,calendar:.current,now:.now)
        return DisclosureGroup("Reschedule in Apple Calendar") {
            if slots.isEmpty { Text("Expand the date range or adjust working hours under Free time.") }
            ForEach(Array(slots.prefix(4)),id:\.start) { slot in
                Button(describe(slot)) { Task { await move(item,to:slot) } }.buttonStyle(.borderless)
            }
            Text("Choose a free time, then review the move in Apple’s editor. Saving may notify attendees.").font(.footnote)
        }
    }

    private func move(_ item:CombinedEntry,to slot:DateInterval) async {
        guard !busy, let key = item.apple?.eventIdentifier, zone == TimeZone.current.identifier else { return }
        await refresh()
        guard loaded else { return }
        let padding = Double(window.gap)*60
        let buffered = DateInterval(start:slot.start.addingTimeInterval(-padding),end:slot.end.addingTimeInterval(padding))
        guard let source = entries.first(where:{ $0.apple?.eventIdentifier == key && $0.span == item.span && $0.title == item.title }),
              let event = source.apple, !source.mirrored, !event.isAllDay, !event.hasRecurrenceRules,
              event.calendar?.allowsContentModifications == true, slot.start > Date.now,
              !entries.contains(where:{ $0.busy && $0.overlaps(buffered) }) else {
            status = "The meeting or availability changed. Compare again."; return
        }
        event.startDate = slot.start
        event.endDate = slot.start.addingTimeInterval(item.span.duration)
        editing = CalendarEditor.Selection(event:event)
    }

    private var availability: some View {
        let offers = window.openings(in: entries, calendar: .current, now: Date())
        return Group {
            Section("Working hours") {
                Stepper("Start • \(window.open):00", value: $window.open, in: 1...(window.close - 1))
                Stepper("End • \(window.close):00", value: $window.close, in: (window.open + 1)...23)
                Toggle("Skip weekends", isOn: $window.weekdaysOnly)
                Stepper("Meeting • \(window.minutes) min", value: $window.minutes, in: 15...180, step: 15)
                Stepper("Travel gap • \(window.gap) min", value: $window.gap, in: 0...60, step: 5)
            }
            Section {
                if offers.isEmpty { Text("No matching time. Adjust the window or meeting length.") }
                else {
                    let summary = offers.map { describe($0) }.joined(separator: "\n")
                    ShareLink(item: "Possible times (" + zone + ")\n" + summary) {
                        Label("Share times without event details", systemImage: "square.and.arrow.up")
                    }
                    LifeFill(field:"occasion",target:$title)
                    TextField("New event title", text: $title).guideField("New event title",empty:title.isEmpty)
                    ForEach(offers, id: \.start) { slot in
                        Button(describe(slot)) { Task { await prepare(slot) } }
                            .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
            } header: { Text("Proposed openings") } footer: {
                Text("Up to two options per half day. Choose a title and time to recheck both calendars and open Apple’s editor. Review your destination calendar and tap Add to save. Existing meetings remain unchanged.")
            }
        }
    }

    private func describe(_ slot: DateInterval) -> String {
        slot.start.formatted() + " – " + slot.end.formatted(date: .omitted, time: .shortened)
    }

    private func invalidate() { entries = []; loaded = false; status = "" }

    private func refresh() async {
        guard !busy, let period = window.range(calendar: .current) else { return }
        busy = true
        defer { busy = false }
        invalidate()
        zone = TimeZone.current.identifier
        do {
            let local = try await apple.events(in: period).filter { $0.endDate > $0.startDate }
            let remote = try await GoogleAgenda.fetch(api)
            guard remote.includesAllDay == true else {
                status = "Update the Compass backend before checking all-day availability."; return
            }
            var combined = local.map { event in
                CombinedEntry(title: event.title ?? "Busy", span: DateInterval(start: event.startDate, end: event.endDate),
                              source: event.calendar?.title ?? "Apple", apple: event, busy: event.availability != .free)
            }
            for event in remote.events {
                guard let span = event.range else { throw URLError(.cannotParseResponse) }
                guard span.start < period.end && span.end > period.start else { continue }
                if let mirror = combined.firstIndex(where: {
                    $0.apple != nil && !$0.mirrored && $0.span == span &&
                    $0.title.localizedCaseInsensitiveCompare(event.title) == .orderedSame
                }) {
                    combined[mirror].mirrored = true
                    combined[mirror].busy = combined[mirror].busy || event.free != true
                } else {
                    combined.append(CombinedEntry(title: event.title, span: span, source: event.allDay == true ? "Google • all day" : "Google", apple: nil, busy: event.free != true))
                }
            }
            entries = combined.sorted { $0.span.start < $1.span.start }
            loaded = true
            status = "Compared " + Date.now.formatted()
        } catch { status = error.localizedDescription }
    }

    private func prepare(_ slot: DateInterval) async {
        guard !busy, zone == TimeZone.current.identifier else { invalidate(); return }
        await refresh()
        guard loaded else { return }
        let padding = TimeInterval(window.gap * 60)
        let padded = DateInterval(start: slot.start.addingTimeInterval(-padding), end: slot.end.addingTimeInterval(padding))
        guard slot.start > Date(), !entries.contains(where: { $0.busy && $0.overlaps(padded) }) else {
            status = "Availability changed. Choose a new opening."
            return
        }
        guard let calendar = apple.store.defaultCalendarForNewEvents else { status = "Choose a default calendar first."; return }
        let event = EKEvent(eventStore: apple.store)
        event.calendar = calendar
        event.title = title
        event.startDate = slot.start
        event.endDate = slot.end
        editing = CalendarEditor.Selection(event: event)
    }
}

private struct CalendarFollowUp: View {
    let event: CombinedEntry
    @Environment(\.modelContext) private var db
    @StateObject private var calendar = CompassCalendar()
    @State private var before = true
    @State private var offset = 30
    @State private var title = ""
    @State private var status = ""
    @State private var saving = false
    private var due: Date {
        (before ? event.span.start : event.span.end).addingTimeInterval(TimeInterval(offset * (before ? -60 : 60)))
    }
    var body: some View {
        CompassForm {
            VStack(alignment:.leading,spacing:8) {
                Label(event.title,systemImage:"calendar").font(.headline)
                Text(event.label)
                Divider()
                Label("\(offset) minutes " + (before ? "before" : "after"),systemImage:before ? "arrow.up.backward" : "arrow.down.forward")
            }.padding().compassCard().fridayLens(.deadline)
            HStack { ForEach([15,30,60,1440],id:\.self) { n in Button(n == 1440 ? "1 d" : "\(n) m") { offset = n } } }.buttonStyle(.bordered)
            Picker("Plan", selection: $before) {
                Text("Prepare").tag(true)
                Text("Follow up").tag(false)
            }.pickerStyle(.segmented)
            Stepper("\(offset) minutes " + (before ? "before start" : "after end"), value: $offset, in: 15...1440, step: 15)
            TextField("Action", text: $title).guideField("Action",empty:title.isEmpty)
            Text(due.formatted())
            if due <= Date() { Text("Choose a future time.") }
            Section {
                Button("Add Compass task") {
                    let store = ModelContext(db.container)
                    let name = title, date = due
                    do {
                        let matching = FetchDescriptor<CompassTask>(predicate: #Predicate { $0.title == name && $0.dueDate == date })
                        guard try store.fetchCount(matching) == 0 else { status = "Already saved."; return }
                        store.insert(CompassTask(title: name, dueDate: date))
                        try store.save()
                        status = "Saved in Tasks."
                    } catch { status = error.localizedDescription }
                }
                Button("Add to default Apple Reminders list") {
                    saving = true
                    Task {
                        defer { saving = false }
                        do {
                            try await calendar.saveReminder(title: title, due: due)
                            status = "Saved in Reminders."
                        } catch { status = error.localizedDescription }
                    }
                }
            } footer: { Text("Apple Reminders may sync to a shared list. Dates stay fixed if the meeting moves.") }
            .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || due <= Date())
            Text(status)
        }
        .disabled(saving)
        .pageIdentity("CalendarFollowUp").navigationTitle("Meeting actions")
        .onAppear { if title.isEmpty { title = event.title } }
    }
}
