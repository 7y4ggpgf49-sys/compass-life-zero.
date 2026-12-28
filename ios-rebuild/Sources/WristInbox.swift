import SwiftData
import SwiftUI
import EventKit

struct WristMessage: Codable, Identifiable {
    let id: UUID
    let sent: Date
    let kind: String
    let value: Int
    let text: String
}

@MainActor final class WristInbox: ObservableObject {
    static let shared = WristInbox()
    @Published private(set) var messages: [WristMessage] = []
    @Published var status = ""
    private let url = URL.applicationSupportDirectory.appending(path:"WatchInbox.json")
    private var readable = false
    private init() { reload() }
    func reload() {
        do {
            messages = try DeviceEnvelope.load([WristMessage].self,from:url,legacy:true) ?? []
            readable = true
        } catch { readable = false; status = "Unable to read protected Watch messages." }
    }
    private func store(_ list:[WristMessage]) {
        do {
            guard readable else { throw CocoaError(.fileReadNoPermission) }
            try DeviceEnvelope.save(list,to:url)
            messages = list
        } catch { status = "Could not save Watch requests. Retry on Watch." }
    }
    func receive(_ item: WristMessage) {
        if !readable { reload() }
        guard readable, item.sent <= Date().addingTimeInterval(300), item.sent > Date().addingTimeInterval(-604800),
              ["Water (oz)","Training (min)","Friday"].contains(item.kind), (1...720).contains(item.value),
              item.text.utf8.count <= 2000, !messages.contains(where:{ $0.id == item.id }) else { return }
        guard messages.count < 100 else { status = "Review the Watch inbox before sending more."; return }
        store(messages + [item])
    }
    func discard(_ item:WristMessage) { store(messages.filter { $0.id != item.id }) }
    func save(_ item:WristMessage,_ container:ModelContainer) {
        guard item.kind != "Friday" else { return }
        let db = ModelContext(container)
        db.autosaveEnabled = false
        let key = "watch:" + item.id.uuidString
        do {
            if try db.fetchCount(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.sourceID == key })) == 0 {
                let entry = DailyRecord(item.kind,item.text,item.value)
                entry.sourceID = key
                entry.created = item.sent
                db.insert(entry)
                try db.save()
            }
            discard(item)
            status = "Saved to Daily log."
        } catch { status = error.localizedDescription }
    }
}

#if !PERSONAL_BUILD
struct WristReview: View {
    @StateObject private var inbox = WristInbox.shared
    @Environment(\.modelContext) private var db
    @EnvironmentObject private var watch: CompassWatchBridge
    @StateObject private var calendar = CompassCalendar()
    @AppStorage("watch.friday.questions") private var questions = false
    @State private var appointments = false
    @State private var money = false
    @State private var sending = false
    let tasks:[CompassTask]
    let goals:[CompassGoal]
    let logs:[DailyRecord]
    let health:Bool
    var body: some View {
        Group {
            Toggle("Allow Friday questions while iPhone is unlocked",isOn:$questions)
            Text("Share task counts and timer status on request. Other questions use available on-device intelligence only.").font(.caption)
            Toggle("Include today’s income and expenses",isOn:$money)
            Toggle("Include next three appointment titles and times",isOn:$appointments)
            Button("Send one-day briefing") {
                Task {
                    sending = true
                    defer { sending = false }
                    do {
                        var titles:[String] = []
                        if appointments {
                            let now = Date()
                            let items = try await calendar.events(in:DateInterval(start:now,duration:86400))
                            titles = items.prefix(3).map { event in
                                let time = event.isAllDay ? "All day" : event.startDate.formatted(date:.abbreviated,time:.shortened)
                                return time + " • " + String((event.title ?? "Busy").prefix(65))
                            }
                        }
                        guard UIApplication.shared.applicationState == .active else { return }
                        watch.sendBriefing(tasks,goals:goals,logs:logs,includeHealth:health,finance:money,appointments:titles)
                    } catch { inbox.status = error.localizedDescription }
                }
            }.disabled(sending)
            Text("Watch inbox").font(.headline)
            if !inbox.status.isEmpty { Text(inbox.status) }
            ForEach(inbox.messages) { item in
                VStack(alignment:.leading) {
                    Text(item.sent.formatted()).font(.caption)
                    if item.kind == "Friday" {
                        Text(item.text).textSelection(.enabled)
                        Button("Review in Friday") { FridayShortcutInbox.shared.offer(.wrist(item.text)) }
                    } else {
                        Text("\(item.kind) • \(item.value) \(item.text)")
                        Button("Approve entry") { inbox.save(item,db.container) }
                    }
                    Button("Discard",role:.destructive) { inbox.discard(item) }
                }.buttonStyle(.bordered)
            }
        }.onAppear { inbox.reload() }
    }
}
#endif
