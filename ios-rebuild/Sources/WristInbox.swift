import SwiftData
import SwiftUI
import EventKit

struct WristMessage: Codable, Identifiable, Equatable {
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
    private let receipts = DeviceEnvelope.file("watch-resolved-v1")
    private var decisions = WristDelivery()
    private init() { reload() }
    func reload() {
        do {
            decisions = try DeviceEnvelope.load(WristDelivery.self,from:receipts) ?? WristDelivery()
            let restored = try DeviceEnvelope.load([WristMessage].self,from:url,legacy:true) ?? []
            messages = restored.filter { decisions.resolved[$0.id] == nil }
            readable = true
        } catch { readable = false; status = "Unable to read protected Watch messages." }
    }
    @discardableResult private func store(_ list:[WristMessage]) -> Bool {
        do {
            guard readable else { throw CocoaError(.fileReadNoPermission) }
            try DeviceEnvelope.save(list,to:url)
            messages = list
            return true
        } catch { readable = false; status = "Could not save Watch requests. Retry on Watch."; return false }
    }
    func receive(_ item: WristMessage) -> Bool {
        if !readable { reload() }
        guard readable,WristDelivery.valid(kind:item.kind,amount:item.value,sent:item.sent,text:item.text,now:Date()) else { return false }
        if decisions.resolved[item.id] != nil { return true }
        if let previous = messages.first(where:{ $0.id == item.id }) { return previous == item }
        guard messages.count < 100 else { status = "Review the Watch inbox before sending more."; return false }
        return store(messages + [item])
    }
    @discardableResult func discard(_ item:WristMessage) -> Bool {
        guard readable,messages.contains(item) else { return false }
        var candidate = decisions
        candidate.resolve(item.id,sent:item.sent,now:Date())
        // Commit the decision before pruning. An interrupted prune is recovered on load.
        do {
            try DeviceEnvelope.save(candidate,to:receipts)
            decisions = candidate
            return store(messages.filter { $0.id != item.id })
        } catch { readable = false; status = "Review decision not verified. Reload before trying again."; return false }
    }
    func save(_ item:WristMessage,_ container:ModelContainer) {
        guard readable, item.kind != "Friday",messages.contains(item) else { return }
        let db = ModelContext(container)
        db.autosaveEnabled = false
        let key = "watch:" + item.id.uuidString
        do {
            let query = FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.sourceID == key })
            if try db.fetchCount(query) == 0 {
                if item.kind == "Training (min)" {
                    let workouts = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Training (min)" }))
                    if workouts.contains(where:{ row in
                        if row.sourceID?.hasPrefix("hk.workout.") == true {
                            return WristDelivery.overlap(start:row.created,duration:row.amount,manualEnd:item.sent,manualMinutes:item.value)
                        }
                        return row.sourceID?.hasPrefix("apple-health:") == true && Calendar.current.isDate(row.created,inSameDayAs:item.sent)
                    }) {
                        status = "Possible duplicate Apple Health workout. Review the existing training log before discarding this request."
                        return
                    }
                }
                let entry = DailyRecord(item.kind,item.text,item.value)
                entry.sourceID = key
                entry.created = item.sent
                db.insert(entry)
                try db.save()
            }
            let rows = try ModelContext(container).fetch(query)
            guard rows.count == 1,let saved = rows.first,saved.category == item.kind,saved.amount == item.value,
                  saved.note == item.text else { status = "A linked entry changed. Review Daily log."; return }
            if discard(item) { status = "Saved and verified in Daily log." }
        } catch { status = "Entry could not be verified. Review Daily log before retrying." }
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
