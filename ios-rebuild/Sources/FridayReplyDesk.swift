import SwiftData
import SwiftUI

struct FridayReplyDesk: View {
    @EnvironmentObject private var api: CompassBackend
    @Environment(\.modelContext) private var db
    @Query(sort:\CompassTask.dueDate) private var tasks:[CompassTask]
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Reply tracker" }) private var metadata:[DailyRecord]
    @ObservedObject private var scanner = FridayReplyMonitor.shared
    @AppStorage("friday.reply.origin") private var origin = ""
    @AppStorage("friday.reply.limit") private var limit = 5
    @AppStorage("friday.reply.interval") private var minutes = 15
    @State private var status = ""
    @AppStorage("replies.bucket") private var bucket = 0
    private var shown:[CompassTask] {
        pending.filter { task in
            switch bucket {
            case 1: return task.dueDate < Date()
            case 2: return scanner.candidates.contains(task.id)
            default: return true
            }
        }
    }
    private var pending:[CompassTask] { tasks.filter { !$0.isComplete && $0.title.hasPrefix("Awaiting reply • ") } }
    var body: some View {
        CompassList {
            Text("Enable tracking in the Compass message composer. After submission Friday creates a task. Confirm replies yourself for Messages or Apple Mail.").font(.caption)
            Toggle("Check linked Gmail while unlocked",isOn:Binding(get:{
                !origin.isEmpty && origin == api.baseURL
            },set:{ enabled in
                origin = enabled ? api.baseURL : ""
                scanner.reset()
                if enabled { Task { await scanner.check(db.container,api:api) } }
            })).disabled(!api.isConfigured)
            Picker("Recent Gmail headers",selection:$limit) {
                ForEach([5,10,20],id:\.self) { Text("\($0)").tag($0) }
            }
            Picker("Check while open",selection:$minutes) {
                ForEach([15,30,60,120],id:\.self) { Text("\($0) min").tag($0) }
            }
            Text("Checks only while unlocked with tracked email pending. Server quotas apply. Review matches before closing tasks.").font(.caption)
            Section("Due for follow-up") {
                Text("\(pending.filter { $0.dueDate < Date() }.count) overdue · \(pending.count) waiting")
            }
            Button("Compare latest Gmail messages now") { Task { await scanner.check(db.container,api:api,manual:true) } }.disabled(scanner.busy || !api.isConfigured || metadata.isEmpty)
            Text(scanner.status)
            Text("Matches sender, subject and a newer timestamp on this device. Verify possible replies before closing. No sent details are uploaded.").font(.caption)
            Text(status)
            Picker("Follow-up status",selection:$bucket) {
                Text("Waiting").tag(0)
                Text("Overdue").tag(1)
                Text("Possible replies").tag(2)
            }.pickerStyle(.segmented)
            if shown.isEmpty { ContentUnavailableView("No matching follow-ups",systemImage:"tray") }
            ForEach(shown) { task in
                VStack(alignment:.leading) {
                    Text(task.title)
                    Text(scanner.candidates.contains(task.id) ? "Possible Gmail reply" : task.dueDate < Date() ? "Follow up now" : "Check by " + task.dueDate.formatted())
                    Button("Mark answered") {
                        do {
                            try TaskProgress.toggle(task,context:db)
                            for row in metadata where row.sourceID == "reply:" + task.id.uuidString { db.delete(row) }
                            try db.save()
                        } catch { status = error.localizedDescription }
                    }.buttonStyle(.borderless)
                }
            }
        }.pageIdentity("FridayReplyDesk").navigationTitle("Replies")
        .onChange(of:api.baseURL) { _,_ in scanner.reset() }
    }
}

@MainActor final class FridayReplyMonitor:ObservableObject {
    static let shared = FridayReplyMonitor()
    @Published var candidates = Set<UUID>()
    @Published var status = ""
    @Published var busy = false
    private var last = Date.distantPast
    private var generation = UUID()
    private struct Inbox: Decodable {
        struct Header: Decodable { let subject,from:String; let date:String? }
        let messages:[Header]
    }
    func reset() {
        generation = UUID()
        last = .distantPast
        candidates.removeAll()
        status = ""
    }
    func check(_ container:ModelContainer,api:CompassBackend,manual:Bool = false) async {
        guard !busy, !Task.isCancelled, UIApplication.shared.applicationState == .active else { return }
        let requested = UserDefaults.standard.integer(forKey:"friday.reply.limit")
        let count = [5,10,20].contains(requested) ? requested : 5
        let interval = max(15,UserDefaults.standard.integer(forKey:"friday.reply.interval"))
        let origin = api.baseURL
        guard manual || (!origin.isEmpty && UserDefaults.standard.string(forKey:"friday.reply.origin") == origin && Date().timeIntervalSince(last) >= 60 * Double(interval)) else { return }
        let token = generation
        busy = true
        defer { busy = false }
        do {
            let db = ModelContext(container)
            let metadata = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Reply tracker" }))
            guard !metadata.isEmpty else { candidates = []; return }
            let ids = Set(metadata.compactMap(\.sourceID))
            let pending = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { !$0.isComplete })).filter { ids.contains("reply:" + $0.id.uuidString) }
            guard !pending.isEmpty else { candidates = []; return }
            last = Date()
            let inbox:Inbox = try await api.post("/gmail/inbox",body:["limit":count])
            guard token == generation, origin == api.baseURL, !Task.isCancelled, UIApplication.shared.applicationState == .active else { return }
            candidates.removeAll()
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier:"en_US_POSIX")
            formatter.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
            for task in pending {
                guard let row = metadata.first(where:{ $0.sourceID == "reply:" + task.id.uuidString }) else { continue }
                let parts = row.note.components(separatedBy:"\n")
                guard parts.count == 2 else { continue }
                for mail in inbox.messages {
                    guard let raw = mail.date?.components(separatedBy:" (").first,
                          let date = formatter.date(from:raw) ?? ISO8601DateFormatter().date(from:raw), date > row.created else { continue }
                    if FridayAdvisor.matchesReply(sender:mail.from,subject:mail.subject,expected:parts[0],original:parts[1]) { candidates.insert(task.id) }
                }
            }
            status = "Checked \(inbox.messages.count) headers at \(Date().formatted(date:.omitted,time:.shortened)). \(candidates.count) possible replies. No match does not rule out a reply."
        } catch { status = error.localizedDescription }
    }
}
