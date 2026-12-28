import SwiftData
import SwiftUI

struct FridayReplyDesk: View {
    @EnvironmentObject private var api: CompassBackend
    @Environment(\.modelContext) private var db
    @Query(sort:\CompassTask.dueDate) private var tasks:[CompassTask]
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Reply tracker" }) private var metadata:[DailyRecord]
    @ObservedObject private var scanner = FridayReplyMonitor.shared
    @AppStorage("friday.reply.origin") private var origin = ""
    @State private var status = ""
    private var pending:[CompassTask] { tasks.filter { !$0.isComplete && $0.title.hasPrefix("Awaiting reply • ") } }
    var body: some View {
        List {
            Text("Enable tracking in the Compass message composer. After submission Friday creates a task. Confirm replies yourself for Messages or Apple Mail.").font(.caption)
            Toggle("Check linked Gmail while unlocked",isOn:Binding(get:{
                !origin.isEmpty && origin == api.baseURL
            },set:{ enabled in
                origin = enabled ? api.baseURL : ""
                scanner.reset()
                if enabled { Task { await scanner.check(db.container,api:api) } }
            })).disabled(!api.isConfigured)
            Text("Checks the five latest inbox headers every 15 minutes while Compass is open and has pending tracked email. Matches are suggestions only.").font(.caption)
            Button("Compare latest Gmail messages now") { Task { await scanner.check(db.container,api:api,manual:true) } }.disabled(scanner.busy || !api.isConfigured || metadata.isEmpty)
            Text(scanner.status)
            Text("Matches sender, subject and a newer timestamp on this device. Verify possible replies before closing. No sent details are uploaded.").font(.caption)
            Text(status)
            ForEach(pending) { task in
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
        }.navigationTitle("Replies")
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
        let origin = api.baseURL
        guard manual || (!origin.isEmpty && UserDefaults.standard.string(forKey:"friday.reply.origin") == origin && Date().timeIntervalSince(last) >= 900) else { return }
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
            let inbox:Inbox = try await api.post("/gmail/inbox")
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
            status = "\(candidates.count) possible replies. No match does not rule out a reply."
        } catch { status = error.localizedDescription }
    }
}
