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
    private struct Candidate: Identifiable {
        let id = UUID()
        let date: Date
        let minutes: Int?
        let source: String
    }
    @State private var detected = [Candidate]()
    @State private var location = ""
    @State private var addresses: [String] = []
    @State private var locationLink = ""
    @State private var links: [String] = []
    @State private var alert = 0
    @State private var reminderSaved = false
    @State private var edit: CalendarEditor.Selection?
    @State private var busy = false

    var body: some View {
        CompassForm {
            ScrollView(.horizontal,showsIndicators:false) {
                HStack {
                    ForEach([1,2,7],id:\.self) { days in
                        Button("In \(days) days") {
                            date = Calendar.current.date(byAdding:.day,value:days,to:Date()) ?? date
                        }
                    }
                }.buttonStyle(.bordered)
            }
            Section("On-device review") {
                Text(String(contents.prefix(500))).textSelection(.enabled)
                if detected.isEmpty { Text("No upcoming dates detected. Set a date below.").font(.caption) }
                ForEach(detected) { match in
                    VStack(alignment: .leading) {
                        Text(verbatim: match.source).font(.caption)
                        Button("Use " + match.date.formatted()) {
                            date = match.date
                            if let length = match.minutes { minutes = length }
                        }
                    }
                }
                NavigationLink("Draft a reply in Apple Mail") { MessageDesk(replySubject: subject) }
                Text("Choose the recipient yourself. No message history is quoted automatically.").font(.caption)
                CorrespondenceShelf(subject: subject, message: contents, restoreLabel: "Use as follow-up title") { saved, _ in
                    title = "Follow up • " + String(saved.prefix(130))
                    status = "Applied saved subject to follow-up title."
                }
            }
            Section {
                TextField("Follow-up title", text: $title).guideField("Follow-up title",empty:title.isEmpty)
                DatePicker("When", selection: $date, in: Date.now...)
                Button("Save follow-up in Compass Tasks") { saveTask() }
                Button(reminderSaved ? "Added to Reminders" : "Add to default Apple Reminders list") {
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            try await calendar.saveReminder(title: title, due: date)
                            reminderSaved = true
                            status = "Added to Apple Reminders."
                        } catch { status = error.localizedDescription }
                    }
                }.disabled(reminderSaved)
                TextField("Event location", text: $location).guideField("Event location",empty:location.isEmpty)
                if !addresses.isEmpty {
                    Menu("Use detected address") {
                        ForEach(addresses, id: \.self) { address in Button(address) { location = address } }
                    }
                }
                if !links.isEmpty {
                    Picker("Optional event link", selection: $locationLink) {
                        Text("None").tag("")
                        ForEach(links, id: \.self) { link in Text(verbatim: link).tag(link) }
                    }
                }
                Picker("Event alert", selection: $alert) {
                    Text("Calendar default").tag(0)
                    ForEach([5, 15, 30, 60], id: \.self) { lead in Text("\(lead) minutes before").tag(lead) }
                }
                Stepper("Event • \(minutes) min", value: $minutes, in: 15...240, step: 15)
                Button("Review in Apple Calendar") { Task { await reviewEvent() } }
            } footer: {
                Text("Check inferred dates and addresses. Event titles, selected locations and links can appear in shared calendars. Treat links as untrusted. Reminders may sync to shared lists.")
            }
            .disabled(busy || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || date <= Date())
            if !status.isEmpty { Text(status) }
        }
        .pageIdentity("MailFollowUp").navigationTitle("Follow up")
        .onChange(of: date) { _, _ in reminderSaved = false }
        .onChange(of: title) { _, _ in reminderSaved = false }
        .task {
            if title.isEmpty { title = "Follow up • " + String(subject.prefix(130)) }
            let text = String(contents.prefix(12000))
            let types: NSTextCheckingResult.CheckingType = [.date, .address, .link]
            let detector = try? NSDataDetector(types: types.rawValue)
            let results = detector?.matches(in: text, range: NSRange(text.startIndex..., in: text)) ?? []
            detected = []
            addresses = []
            links = []
            for match in results {
                guard let range = Range(match.range, in: text) else { continue }
                let source = String(text[range])
                switch match.resultType {
                case .date:
                    guard let when = match.date, when > Date.now, detected.count < 6 else { continue }
                    let seconds = match.duration
                    let length = (900.0...14400.0).contains(seconds) ? Int(seconds / 60) : nil
                    detected.append(Candidate(date: when, minutes: length, source: source))
                case .address:
                    if addresses.count < 5 && !addresses.contains(source) { addresses.append(source) }
                case .link:
                    if let url = match.url, url.scheme == "https", url.host != nil, url.user == nil, url.password == nil,
                       links.count < 5, !links.contains(url.absoluteString) { links.append(url.absoluteString) }
                default: break
                }
            }
        }
        .orbitSheet(item: $edit) { item in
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
            if !location.isEmpty { event.location = location }
            if !locationLink.isEmpty { event.url = URL(string: locationLink) }
            if alert > 0 { event.addAlarm(EKAlarm(relativeOffset: -Double(alert * 60))) }
            event.startDate = date
            event.endDate = interval.end
            status = ""
            edit = CalendarEditor.Selection(event: event)
        } catch { status = error.localizedDescription }
    }
}
