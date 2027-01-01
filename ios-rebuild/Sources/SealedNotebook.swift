import SwiftUI
import CryptoKit
import SwiftData

struct SealedNotebook: View {
    @Environment(\.modelContext) private var db
    @Environment(\.scenePhase) private var phase
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Sealed note" },sort:\DailyRecord.created,order:.reverse)
    private var notes:[DailyRecord]
    @State private var draft = ""
    @State private var opened = ""
    @State private var message = ""
    @State private var removing:DailyRecord?
    var body:some View {
        CompassForm("SealedNotebook",["Encrypted with your recovery key", "Saved notes"]) {
            HStack {
                Image(systemName:opened.isEmpty ? "lock.shield" : "lock.open").font(.title)
                Text("\(notes.count) sealed notes")
                Spacer()
                if !opened.isEmpty { Button("Hide text") { opened = "" }.buttonStyle(.bordered) }
            }.padding().compassCard()
            Section("Encrypted with your recovery key") {
                Text("Keep the key separately. Changing or losing it can prevent access. Leaving clears unsaved text.").font(.caption)
                TextField("Private note",text:$draft,axis:.vertical)
                    .autocorrectionDisabled().textInputAutocapitalization(.never)
                Button("Seal note") { seal() }.disabled(draft.isEmpty || draft.utf8.count > 4096)
                Text("\(draft.utf8.count) / 4096 bytes").font(.caption)
                if !message.isEmpty { Text(message) }
            }.id("Encrypted with your recovery key")
            if !opened.isEmpty {
                Section("Revealed") {
                    Text(verbatim:opened)
                    Button("Hide") { opened = "" }
                }
            }
            Section("Saved notes") {
                ForEach(notes) { row in
                    Button(row.created.formatted()) { reveal(row) }
                        .swipeActions { Button("Delete",role:.destructive) { removing = row } }
                }
            }.id("Saved notes")
        }
        .pageIdentity("SealedNotebook").navigationTitle("Sealed notes").privacySensitive()
        .onChange(of:phase) { _,p in if p != .active { clear() } }
        .onDisappear { clear() }
        .confirmationDialog("Delete this note? Backup copies may remain.",isPresented:Binding(get:{ removing != nil },set:{ if !$0 { removing = nil } }),titleVisibility:.visible) {
            Button("Delete",role:.destructive) {
                guard let row = removing else { return }
                clear()
                db.delete(row)
                do { try db.save() } catch { db.rollback(); message = "Unable to delete." }
            }
        }
    }
    private func clear() { draft = ""; opened = "" }
    private func seal() {
        let id = "notebook-v1-" + UUID().uuidString
        do {
            let box = try AES.GCM.seal(Data(draft.utf8),using:LocalSnapshot.key(),authenticating:Data(id.utf8))
            guard let data = box.combined else { throw CocoaError(.fileWriteUnknown) }
            let row = DailyRecord("Sealed note",data.base64EncodedString(),0)
            row.sourceID = id
            let context = ModelContext(db.container)
            context.insert(row)
            try context.save()
            clear()
            message = "Note sealed."
        } catch { message = error.localizedDescription }
    }
    private func reveal(_ row:DailyRecord) {
        opened = ""
        message = ""
        do {
            guard let id = row.sourceID, id.hasPrefix("notebook-v1-"), let data = Data(base64Encoded:row.note) else { throw CocoaError(.fileReadCorruptFile) }
            let bytes = try AES.GCM.open(AES.GCM.SealedBox(combined:data),using:LocalSnapshot.key(),authenticating:Data(id.utf8))
            opened = String(decoding:bytes,as:UTF8.self)
        } catch { message = "Check the original recovery key and the saved note." }
    }
}
