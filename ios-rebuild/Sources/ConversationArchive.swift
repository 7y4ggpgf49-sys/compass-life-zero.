import SwiftData
import SwiftUI

struct ConversationArchive: View {
    @Environment(\.modelContext) private var db
    @Query(filter: #Predicate<DailyRecord> { $0.category == "Chat archive" }, sort: \DailyRecord.created, order: .reverse)
    private var entries: [DailyRecord]
    @State private var search = ""
    @State private var message = ""
    private var filtered: [DailyRecord] { entries.filter { search.isEmpty || $0.note.localizedCaseInsensitiveContains(search) } }
    var body: some View {
        List {
            Text("Saved on this device only. Opening a conversation does not send it to a provider.").font(.caption)
            if !message.isEmpty { Text(message) }
            ForEach(filtered) { entry in
                NavigationLink {
                    ScrollView { Text(entry.note).textSelection(.enabled).padding() }
                        .navigationTitle("Transcript")
                } label: {
                    VStack(alignment: .leading) {
                        Text(entry.created.formatted()).font(.caption)
                        Text(String(entry.note.prefix(140))).lineLimit(2)
                    }
                }
            }.onDelete { offsets in
                let snapshot = filtered
                for index in offsets { db.delete(snapshot[index]) }
                do { try db.save() } catch { db.rollback(); message = error.localizedDescription }
            }
        }.navigationTitle("Saved chats").searchable(text: $search)
    }
}
