import SwiftData
import SwiftUI

struct ConversationArchive: View {
    @Environment(\.modelContext) private var db
    @Query(filter: #Predicate<DailyRecord> { $0.category == "Chat archive" }, sort: \DailyRecord.created, order: .reverse)
    private var entries: [DailyRecord]
    @State private var deleting:PersistentIdentifier?
    @State private var search = ""
    @State private var message = ""
    @AppStorage("archive.days") private var days = 0
    private var filtered: [DailyRecord] {
        let start = Calendar.current.date(byAdding:.day,value:-days,to:.now) ?? .now
        return entries.filter {
            (days == 0 || $0.created >= start) && (search.isEmpty || $0.note.localizedCaseInsensitiveContains(search))
        }
    }
    var body: some View {
        CompassList {
            Text("Saved on this device only. Opening a conversation does not send it to a provider.").font(.caption)
            if !message.isEmpty { Text(message) }
            Picker("Saved within",selection:$days) {
                Text("Week").tag(7)
                Text("Month").tag(30)
                Text("All time").tag(0)
            }.pickerStyle(.segmented)
            if filtered.isEmpty {
                ContentUnavailableView("No saved chats here", systemImage:"text.bubble",description:Text("Clear the filters or enable chat archiving in Friday settings."))
            }
            ForEach(filtered) { entry in
                NavigationLink {
                    ScrollView { Text(entry.note).textSelection(.enabled).padding() }
                        .pageIdentity("ConversationArchive").navigationTitle("Transcript")
                } label: {
                    VStack(alignment: .leading) {
                        Text(entry.created.formatted()).font(.caption)
                        Text(String(entry.note.prefix(140))).lineLimit(2)
                    }
                }
                .swipeActions(edge:.trailing,allowsFullSwipe:false) {
                    Button("Delete",role:.destructive) { deleting = entry.persistentModelID }
                }
            }
        }
        .confirmationDialog("Delete this saved transcript?",isPresented:Binding(get:{ deleting != nil },set:{ if !$0 { deleting = nil } }),titleVisibility:.visible,presenting:deleting) { id in
            Button("Delete transcript",role:.destructive) {
                guard let row = entries.first(where:{ $0.persistentModelID == id }) else { return }
                let key = row.sourceID
                db.delete(row)
                do {
                    try db.save()
                    let prefs = UserDefaults.standard
                    if let key,prefs.string(forKey:"friday.lastChat") == key { prefs.removeObject(forKey:"friday.lastChat") }
                } catch { db.rollback(); message = error.localizedDescription }
            }
        }.pageIdentity("ConversationArchive").navigationTitle("Saved chats").searchable(text: $search)
    }
}

// Saved transcripts may contain local-only commands. Show them as text and
// require a separate review of the exact excerpt before any network request.
struct ConversationRecall: View {
    let attach: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Chat archive" },
           sort:\DailyRecord.created,order:.reverse) private var chats:[DailyRecord]
    @State private var query = ""
    @State private var excerpt = ""
    @State private var showReview = false
    private var results: [DailyRecord] {
        chats.filter { query.isEmpty || $0.note.localizedCaseInsensitiveContains(query) }
    }
    var body: some View {
        NavigationStack {
            CompassList {
                ProgressView(value:Double(min(1000,excerpt.utf16.count)),total:1000) {
                    Text("\(results.count) matching chats")
                } currentValueLabel: { Text("\(excerpt.utf16.count) / 1,000") }
                Section("Collect passages") {
                    Text("Add passages from one or more chats, then edit the excerpt. Local commands, personal details and AI replies can all appear in saved chats.").font(.caption)
                    if results.isEmpty { Text("No saved chats match.") }
                    ForEach(results.prefix(40)) { chat in
                        DisclosureGroup(chat.created.formatted() + " • " + String(chat.note.prefix(40))) {
                            let passages = chat.note.components(separatedBy:"\n\n")
                                .filter { query.isEmpty || $0.localizedCaseInsensitiveContains(query) }
                            ForEach(Array(passages.suffix(25).enumerated()),id:\.offset) { _,text in
                                VStack(alignment:.leading) {
                                    Text(verbatim:text).lineLimit(5)
                                    Button("Add passage") {
                                        excerpt = FridayPlanning.clip(excerpt + (excerpt.isEmpty ? "" : "\n") + text,units:1000)
                                    }.disabled(excerpt.utf16.count >= 1000)
                                }.buttonStyle(.borderless)
                            }
                        }
                    }
                }
            }.searchable(text:$query,prompt:"Search saved conversations")
            .pageIdentity("ConversationRecall").navigationTitle("Recall a chat")
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.confirmationAction) { Button("Review") { showReview = true }.disabled(excerpt.isEmpty) }
            }
            .orbitSheet(isPresented:$showReview) {
                NavigationStack {
                    CompassForm {
                        Text("Sending your next AI chat will include this edited excerpt. It will be excluded from subsequent AI history, and the free backup route will be disabled for this request.")
                        TextEditor(text:$excerpt).frame(minHeight:170)
                        Text("\(excerpt.utf16.count) / 1,000 • Long passages were trimmed to fit.").font(.caption)
                        Button("Attach to next AI chat") {
                            showReview = false
                            attach(excerpt)
                        }.disabled(excerpt.utf16.count > 1000 || excerpt.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                        Button("Clear text") { excerpt = "" }
                    }.pageIdentity("ConversationRecall").navigationTitle("Review exact text")
                    .toolbar { Button("Back") { showReview = false } }
                }
            }
        }
    }
}
