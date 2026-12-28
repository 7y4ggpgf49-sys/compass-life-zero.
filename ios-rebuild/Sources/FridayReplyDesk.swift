import SwiftData
import SwiftUI

struct FridayReplyDesk: View {
    @EnvironmentObject private var api: CompassBackend
    @Environment(\.modelContext) private var db
    @Query(sort:\CompassTask.dueDate) private var tasks:[CompassTask]
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Reply tracker" }) private var metadata:[DailyRecord]
    @State private var candidates = Set<UUID>()
    @State private var status = ""
    @State private var busy = false
    private struct Inbox: Decodable {
        struct Header: Decodable { let subject,from:String; let date:String? }
        let messages:[Header]
    }
    private var pending:[CompassTask] { tasks.filter { !$0.isComplete && $0.title.hasPrefix("Awaiting reply • ") } }
    var body: some View {
        List {
            Text("Enable tracking in the Compass message composer. After submission Friday creates a task. Confirm replies yourself for Messages or Apple Mail.").font(.caption)
            Button("Compare with latest five linked Gmail messages") { Task { await scan() } }.disabled(busy || !api.isConfigured || metadata.isEmpty)
            Text("Matches sender, subject and a newer timestamp on this device. Verify possible replies before closing. No sent details are uploaded.").font(.caption)
            Text(status)
            ForEach(pending) { task in
                VStack(alignment:.leading) {
                    Text(task.title)
                    Text(candidates.contains(task.id) ? "Possible Gmail reply" : task.dueDate < Date() ? "Follow up now" : "Check by " + task.dueDate.formatted())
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
        .onChange(of:api.baseURL) { _,_ in candidates.removeAll() }
    }
    @MainActor private func scan() async {
        busy = true
        defer { busy = false }
        candidates.removeAll()
        do {
            let inbox:Inbox = try await api.post("/gmail/inbox")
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
