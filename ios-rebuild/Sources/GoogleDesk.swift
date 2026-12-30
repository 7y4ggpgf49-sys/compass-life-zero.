import SwiftUI
import SwiftData
import EventKit

private struct GoogleAccess: Decodable {
    let authorized: Bool
    let writeConfigured, sendConfigured: Bool?
}

struct GoogleAgenda: Decodable {
    let includesAllDay: Bool?
    static var day: DateFormatter {
        let format = DateFormatter()
        format.locale = Locale(identifier:"en_US_POSIX")
        format.calendar = Calendar(identifier:.gregorian)
        format.timeZone = .current
        format.dateFormat = "yyyy-MM-dd"
        format.isLenient = false
        return format
    }
    @MainActor static func fetch(_ api:CompassBackend) async throws -> Self {
        try await api.post("/calendar/refresh",body:["includeAllDay":true])
    }
    @MainActor static func occupied(_ api:CompassBackend,in query:DateInterval) async throws -> [DateInterval] {
        let now = Date()
        guard query.start > now.addingTimeInterval(-6*86400),query.end < now.addingTimeInterval(89*86400) else {
            throw VaultProblem("Choose a planning window within Google calendar coverage.")
        }
        let agenda = try await fetch(api)
        guard agenda.includesAllDay == true else { throw VaultProblem("Update the backend to include all-day events.") }
        var result = [DateInterval]()
        for event in agenda.events where event.free != true {
            guard let range = event.range else { throw VaultProblem("A Google event has an unreadable time.") }
            if range.intersects(query) { result.append(range) }
        }
        return result
    }
    struct Appointment: Identifiable, Decodable {
        let id, title, start, end: String
        let allDay, free: Bool?
        let moveTag: String?
        static func parse(_ value: String) -> Date? {
            let format = ISO8601DateFormatter()
            if let date = format.date(from: value) { return date }
            format.formatOptions.insert(.withFractionalSeconds)
            return format.date(from: value)
        }
        var range: DateInterval? {
            if allDay == true {
                let formatter = GoogleAgenda.day
                guard let a = formatter.date(from:start), let b = formatter.date(from:end), b > a else { return nil }
                return DateInterval(start:a,end:b)
            }
            guard let a = Self.parse(start), let b = Self.parse(end), b > a else { return nil }
            return DateInterval(start: a, end: b)
        }
    }
    let events: [Appointment]
}

private struct GoogleReceipt: Decodable {
    let id: String
    let sent, created: Bool?
}

struct GoogleDesk: View {
    @EnvironmentObject private var api: CompassBackend
    @State private var removal:GoogleAgenda.Appointment?
    @State private var loadedFrom = ""
    @Environment(\.scenePhase) private var phase
    @State private var mail: GoogleAccess?
    @State private var calendar: GoogleAccess?
    @State private var events = [GoogleAgenda.Appointment]()
    @State private var checking = false
    @State private var status = ""
    @State private var loaded = false
    @State private var query = ""

    var body: some View {
        CompassList {
            Section {
                NavigationLink("Configure private backend") { NativeBackendSettingsScreen() }
                NavigationLink("Manage Gmail account") { GoogleConsentView(service:"gmail") }
                NavigationLink("Manage Calendar account") { GoogleConsentView(service:"calendar") }
                Button("Verify Gmail authorization") { Task { await verify(mailbox: true) } }
                if mail?.authorized == true {
                    Label("Gmail read access verified", systemImage: "checkmark.shield")
                    if mail?.sendConfigured == true {
                        NavigationLink("Compose with linked Gmail") { GoogleCompose() }
                    } else { Text("Gmail sending is disabled on this server.") }
                }
                Button("Verify Google Calendar access") { Task { await verify(mailbox: false) } }
                if calendar?.authorized == true {
                    Label("Calendar read access verified", systemImage: "checkmark.shield")
                    NavigationLink("Compare Apple and Google calendars") { CombinedPlanner() }
                    if calendar?.writeConfigured == true {
                        NavigationLink("Resolve Google conflicts") { GoogleConflictDesk() }
                        NavigationLink("Review a new Google event") { GoogleEventEditor() }
                    }
                }
                if checking { ProgressView() }
                if !status.isEmpty { Text(status).font(.callout) }
            } footer: {
                Text("Uses the Google accounts authorized by your backend. Configure OAuth consent and refresh credentials there. Compass does not request a Google password. A read check cannot verify write permissions.")
            }
            if calendar?.authorized == true {
                Section("Calendar events • past week and next 90 days") {
                    Button("Refresh Google Calendar") { Task { await refresh() } }
                    Button("Clear displayed calendar copy") { events = []; loaded = false; status = "Removed from this screen. Google Calendar is unchanged." }
                    if loaded {
                        TextField("Filter by title", text: $query)
                        if events.isEmpty { Text("No events returned.") }
                        ForEach(events.filter { query.isEmpty || $0.title.localizedCaseInsensitiveContains(query) }) { event in
                            VStack(alignment: .leading) {
                                Text(event.title).fridayLens(.deadline)
                                if calendar?.writeConfigured == true,event.moveTag != nil,let interval = event.range,interval.start > Date() {
                                    Button("Delete owned event…",role:.destructive) { removal = event }.buttonStyle(.borderless)
                                }
                                if event.allDay == true { Text("All day • " + event.start + " until " + event.end + " (exclusive)").font(.caption) }
                                else if let range = event.range {
                                    Text(range.start.formatted() + " – " + range.end.formatted()).font(.caption).fridayLens()
                                } else { Text(event.start + " – " + event.end).font(.caption) }
                            }
                        }
                    }
                }
            }
        }
        .disabled(checking)
        .alert("Delete this event in Google Calendar?",isPresented:Binding(get:{ removal != nil },set:{ if !$0 { removal = nil } }),presenting:removal) { event in
            Button("Delete event",role:.destructive) { Task { await delete(event) } }
            Button("Cancel",role:.cancel) {}
        } message: { event in Text(event.title+" · "+event.start) }
        .pageIdentity("GoogleDesk").navigationTitle("Google services")
        .onChange(of: api.baseURL) { _, _ in
            events = []; calendar = nil; mail = nil; loaded = false; status = ""
        }
    }

    private func verify(mailbox: Bool) async {
        guard !checking else { return }
        checking = true
        defer { checking = false }
        status = ""
        if mailbox { mail = nil } else { calendar = nil; events = []; loaded = false }
        do {
            let result: GoogleAccess = try await api.post(mailbox ? "/gmail/check" : "/calendar/check")
            if mailbox { mail = result } else { calendar = result }
            if !result.authorized { status = "Google authorization unavailable." }
        } catch { status = error.localizedDescription }
    }

    @MainActor private func delete(_ event:GoogleAgenda.Appointment) async {
        struct Receipt:Decodable { let id:String; let deleted:Bool }
        guard !checking,phase == .active,api.baseURL == loadedFrom,let tag = event.moveTag else { return }
        checking = true
        defer { checking = false }
        do {
            let receipt:Receipt = try await api.post("/calendar/delete",body:["confirm":"DELETE OWN EVENT","id":event.id,"tag":tag,"start":event.start,"end":event.end,"title":event.title])
            guard receipt.deleted,receipt.id == event.id else { throw URLError(.badServerResponse) }
            events.removeAll { $0.id == event.id }
            status = "Google confirmed deletion."
        } catch { status = "Deletion unconfirmed. Refresh before retrying. "+error.localizedDescription }
    }
    private func refresh() async {
        checking = true
        defer { checking = false }
        events = []; loaded = false; status = ""
        do {
            let agenda: GoogleAgenda = try await GoogleAgenda.fetch(api)
            if agenda.includesAllDay != true { status = "Older backend • only timed events available." }
            let dated = agenda.events.map { ($0.range?.start ?? Date.distantPast, $0) }
            events = dated.sorted { $0.0 < $1.0 }.map { $0.1 }
            loadedFrom = api.baseURL
            loaded = true
        } catch { status = error.localizedDescription }
    }
}

private struct GoogleEventEditor: View {
    @EnvironmentObject private var api: CompassBackend
    @StateObject private var apple = CompassCalendar()
    @State private var title = ""
    @State private var start = Date().addingTimeInterval(3600)
    @AppStorage("saved.GoogleDesk.minutes") private var minutes = 30
    @AppStorage("saved.GoogleDesk.allDay") private var allDay = false
    @AppStorage("saved.GoogleDesk.days") private var days = 1
    @AppStorage("saved.GoogleDesk.compareApple") private var compareApple = true
    @State private var id = UUID()
    @State private var confirm = false
    @State private var busy = false
    @State private var status = ""
    @State private var alternatives = [Date]()
    private var first: Date { allDay ? Calendar.current.startOfDay(for:start) : start }
    private func finish(_ date:Date) -> Date {
        allDay ? (Calendar.current.date(byAdding:.day,value:days,to:date) ?? date) : date.addingTimeInterval(Double(minutes * 60))
    }
    private func description(_ date:Date) -> String {
        if allDay { return date.formatted(date:.abbreviated,time:.omitted) + " • \(days) day(s)" }
        return date.formatted() + " – " + finish(date).formatted()
    }
    private var signature: String {
        [title,first.ISO8601Format(),finish(first).ISO8601Format(),String(allDay),String(compareApple),api.baseURL].joined(separator:"|")
    }

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
            Label("Google Calendar",systemImage:"calendar.badge.plus")
            LifeFill(field:"occasion",target:$title)
                TextField("Event title", text: $title).font(.title.bold()).guideField("Event title",empty:title.isEmpty)
            Toggle("All day",isOn:$allDay)
            DatePicker("Starts", selection:$start, in:Calendar.current.startOfDay(for:.now)...Date.now.addingTimeInterval(89*86400),
                       displayedComponents:allDay ? [.date] : [.date,.hourAndMinute])
            if allDay { Stepper("Days • \(days)",value:$days,in:1...31) }
            else { Stepper("Duration • \(minutes) min", value:$minutes,in:15...480,step:15) }
            Label(description(first),systemImage:allDay ? "sun.max" : "clock").font(.headline)
                .padding().frame(maxWidth:.infinity,alignment:.leading).compassCard().fridayLens(.deadline)
            Toggle("Check Apple calendars too",isOn:$compareApple)
            Text("Checks busy events on the linked Google calendar. Apple events stay on your device. Participants may see your event title.").font(.caption)
            Button("Review event") { confirm = true }.compassAction()
                .disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || title.utf16.count > 140)
            if busy { ProgressView() }
            Text(status)
            if !alternatives.isEmpty {
                VStack(alignment:.leading) {
                    Text("Choose a free time").font(.headline)
                    ForEach(alternatives,id:\.self) { date in
                        Button(description(date)) { start = date }
                    }
                }
            }
        }.padding()
        }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
        .pageIdentity("GoogleEventEditor").navigationTitle("Google event")
        .disabled(busy)
        .onChange(of:signature) { _,_ in id = UUID(); alternatives = []; status = "" }
        .alert("Publish to Google Calendar?", isPresented:$confirm) {
            Button("Publish event") { Task { await publish() } }
            Button("Cancel",role:.cancel) {}
        } message: { Text(title + "\n" + description(first) + "\n" + api.baseURL) }
    }

    private func publish() async {
        guard !busy else { return }
        let snapshot = signature, from = first, until = finish(first)
        let horizon = Date.now.addingTimeInterval(89*86400)
        guard from >= (allDay ? Calendar.current.startOfDay(for:.now) : Date.now), until > from, until <= horizon else {
            status = "Choose a future time or an all-day event starting today or later and ending within 89 days."; return
        }
        busy = true
        defer { busy = false }
        alternatives = []
        status = ""
        do {
            let agenda = try await GoogleAgenda.fetch(api)
            guard agenda.includesAllDay == true else {
                status = "Update the Compass backend for all-day conflict checks before publishing."; return
            }
            var spans = try agenda.events.filter { $0.free != true }.map { event -> DateInterval in
                guard let range = event.range else { throw URLError(.cannotParseResponse) }
                return range
            }
            if compareApple {
                let events = try await apple.events(in:DateInterval(start:from,end:horizon))
                spans += events.filter { $0.availability != .free && $0.endDate > $0.startDate }
                    .map { DateInterval(start:$0.startDate,end:$0.endDate) }
            }
            try Task.checkCancellation()
            guard snapshot == signature else { status = "Details changed. Review again."; return }
            func available(_ date:Date) -> Bool {
                let end = finish(date)
                return end <= horizon && !spans.contains { $0.start < end && $0.end > date }
            }
            guard available(from) else {
                for step in 1...(allDay ? 89 : 672) {
                    guard let next = Calendar.current.date(byAdding:allDay ? .day : .minute,value:allDay ? step : 15*step,to:from),
                          available(next) else { continue }
                    alternatives.append(next)
                    if alternatives.count == 3 { break }
                }
                status = "Conflict found. Nothing saved. Choose a free time."
                return
            }
            let receipt: GoogleReceipt = try await api.post("/calendar/publish",body:[
                "id":id.uuidString,"title":title,"allDay":allDay,
                "start":allDay ? GoogleAgenda.day.string(from:from) : from.ISO8601Format(),
                "end":allDay ? GoogleAgenda.day.string(from:until) : until.ISO8601Format()
            ])
            guard receipt.created == true, !receipt.id.isEmpty else { throw URLError(.badServerResponse) }
            status = "Google Calendar confirmed creation. Refresh to see the event."
        } catch { status = error.localizedDescription + " Check Google Calendar before retrying." }
    }
}

private struct GoogleCompose: View {
    @EnvironmentObject private var api: CompassBackend
    @State private var to = ""
    @State private var subject = ""
    @State private var message = ""
    @State private var request = UUID()
    @State private var review = false
    @State private var sending = false
    @State private var status = ""
    @State private var picker = false
    @State private var origin = ""

    var body: some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
            Label("New Gmail draft",systemImage:"envelope.open")
            TextField("One recipient", text: $to).keyboardType(.emailAddress)
                .textInputAutocapitalization(.never).autocorrectionDisabled()
            Button("Choose email address",systemImage:"person.crop.circle.badge.plus") { picker = true }
            Divider()
            TextField("Subject", text: $subject).font(.title2.bold())
            TextField("Message", text: $message, axis: .vertical).lineLimit(8...20)
                .padding().compassCard().guideField("Message",empty:message.isEmpty)
            Text("\(message.utf16.count.formatted()) / 12,000").monospacedDigit().font(.caption)
            Button("Review Gmail message") {
                subject = subject.trimmingCharacters(in: .whitespacesAndNewlines)
                origin = api.baseURL
                review = true
                status = ""
            }
            .compassAction()
            .disabled(!to.contains("@") || to.contains(where: { $0.isWhitespace }) ||
                      subject.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                      message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ||
                      subject.utf16.count > 180 || message.utf16.count > 12000)
            Text(status)
        }.padding()
        }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
        .pageIdentity("GoogleCompose").navigationTitle("Linked Gmail")
        .onChange(of: to) { _, _ in request = UUID() }
        .onChange(of: subject) { _, _ in request = UUID() }
        .onChange(of: message) { _, _ in request = UUID() }
        .sheet(isPresented: $picker) {
            ContactAddressPicker(email: true) { selected in
                picker = false
                if let selected { to = selected }
            }
        }
        .orbitSheet(isPresented: $review) {
            NavigationStack {
                CompassList {
                    Section("Configured Gmail account via " + origin) {
                        Text(verbatim: to)
                        Text(verbatim: subject)
                        Text(verbatim: message).textSelection(.enabled)
                    }
                    if !status.isEmpty { Text(status) }
                    if sending { ProgressView() }
                    Button("Send this exact email", role: .destructive) { Task { await send() } }
                        .disabled(sending || api.baseURL != origin)
                }
                .pageIdentity("GoogleCompose").navigationTitle("Confirm email")
                .toolbar { Button("Cancel") { review = false }.disabled(sending) }
            }.interactiveDismissDisabled(sending)
        }
    }

    private func send() async {
        guard review, !sending, api.baseURL == origin else { return }
        sending = true
        defer { sending = false }
        do {
            let receipt: GoogleReceipt = try await api.post("/gmail/send", body: [
                "to": to, "subject": subject, "body": message, "requestId": request.uuidString,
                "confirm": "SEND EXACT EMAIL"
            ])
            guard receipt.sent == true, !receipt.id.isEmpty else { throw URLError(.badServerResponse) }
            status = "Gmail accepted the message. Delivery is unconfirmed."
            review = false
            to = ""; subject = ""; message = ""
        } catch {
            status = error.localizedDescription + " Check Gmail Sent before editing or trying again. An unchanged retry uses the same request ID."
        }
    }
}
