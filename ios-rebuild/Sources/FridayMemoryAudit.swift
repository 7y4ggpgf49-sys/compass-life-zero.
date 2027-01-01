import SwiftUI
import SwiftData

struct FridayMemoryAudit: View {
    @Environment(\.modelContext) private var db
    @Query(sort:\CompassMemory.updatedAt,order:.reverse) private var notes:[CompassMemory]
    @Query(sort:\DailyRecord.created,order:.reverse) private var records:[DailyRecord]
    private var history:[DailyRecord] {
        let kinds:Set<String> = ["Memory snapshot","Memory revision","Chat archive"]
        return records.filter { kinds.contains($0.category) }
    }
    @AppStorage("friday.memory.timeline") private var enabled = false
    @State private var search = ""
    @State private var status = ""
    @State private var review: CompassMemory?
    @State private var original = ""
    @State private var revision = Date()
    @State private var replacement = ""
    @State private var agree = false

    @MainActor static func capture(_ container: ModelContainer) throws {
        guard UserDefaults.standard.bool(forKey:"friday.memory.timeline") else { return }
        let db = ModelContext(container)
        db.autosaveEnabled = false
        let existing = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Memory snapshot" }))
        let keys = Set(existing.compactMap(\.sourceID))
        for note in try db.fetch(FetchDescriptor<CompassMemory>()) where MemoryPolicy.permitted(note.id) {
            let id = "snapshot:" + note.id.uuidString + ":" + String(note.updatedAt.timeIntervalSince1970)
            if keys.contains(id) { continue }
            let row = DailyRecord("Memory snapshot",note.title + "\n" + note.content,0)
            row.sourceID = id
            row.created = note.updatedAt
            db.insert(row)
        }
        if db.hasChanges { try db.save() }
    }
    private func updated(_ note:CompassMemory) -> CompassMemory? {
        notes.first { $0.updatedAt > note.updatedAt && $0.title.localizedCaseInsensitiveCompare(note.title) == .orderedSame && $0.content != note.content && MemoryPolicy.permitted($0.id) }
    }
    private var risks: [CompassMemory] {
        notes.filter { MemoryPolicy.permitted($0.id) && (Date().timeIntervalSince($0.updatedAt) > 90*86400 || updated($0) != nil) }
    }
    var body: some View {
        CompassList("FridayMemoryAudit",["Memory timeline", "Possible conflicts and memories over 90 days old", "Saved versions, corrections and chats"]) {
            Section("Memory timeline") {
                Toggle("Keep versions of eligible memories",isOn:$enabled)
                    .onChange(of:enabled) { _,on in
                        if on { do { try Self.capture(db.container) } catch { status = error.localizedDescription } }
                    }
                Text("Captures eligible versions observed while Compass is active. Daily log copies may enter backups and remain after the original is removed. Turn off tracking before deleting snapshots.").font(.caption)
                Text(status)
            }.id("Memory timeline")
            Section("Possible conflicts and memories over 90 days old") {
                ForEach(risks) { note in
                    Button {
                        review = note
                        original = note.content
                        revision = note.updatedAt
                        replacement = updated(note)?.content ?? note.content
                    } label: {
                        VStack(alignment:.leading) {
                            Text(note.title)
                            Text(updated(note) == nil ? "Check accuracy" : "Newer conflicting value found").font(.caption)
                        }
                    }
                }
            }.id("Possible conflicts and memories over 90 days old")
            Section("Saved versions, corrections and chats") {
                ForEach(history.filter { search.isEmpty || $0.note.localizedCaseInsensitiveContains(search) }) { row in
                    DisclosureGroup(row.created.formatted() + " • " + row.category) {
                        Text(verbatim:row.note)
                        if row.category == "Memory snapshot" && !enabled {
                            Button("Remove snapshot",role:.destructive) {
                                db.delete(row)
                                do { try db.save() } catch { db.rollback(); status = error.localizedDescription }
                            }
                        }
                    }
                }
            }.id("Saved versions, corrections and chats")
        }.searchable(text:$search).pageIdentity("FridayMemoryAudit").navigationTitle("Memory audit")
        .orbitSheet(item:$review) { note in
            NavigationStack {
                CompassForm {
                    Section("Current value") { Text(verbatim:original) }
                    Section("Proposed value • verify before saving") { TextEditor(text:$replacement).frame(minHeight:120) }
                    Button("Review and approve") { agree = true }.disabled(replacement.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    Button("Cancel") { review = nil }
                }.pageIdentity("FridayMemoryAudit").navigationTitle(note.title)
                .confirmationDialog("Save the reviewed value? AI sharing permissions must be renewed.",isPresented:$agree,titleVisibility:.visible) {
                    Button("Approve update") { apply(note.id) }
                }
            }
        }
    }

    private func apply(_ id:UUID) {
        let context = ModelContext(db.container)
        context.autosaveEnabled = false
        do {
            guard let current = try context.fetch(FetchDescriptor<CompassMemory>(predicate:#Predicate { $0.id == id })).first,
                  MemoryPolicy.permitted(id), current.updatedAt == revision, current.content == original else {
                throw TaskProgress.Problem("Memory changed since review. Reopen it.")
            }
            if enabled { context.insert(DailyRecord("Memory revision",current.title + "\n" + original,0)) }
            current.content = replacement
            current.updatedAt = Date()
            try context.save()
            status = "Memory updated."
        } catch { status = error.localizedDescription }
        review = nil
    }
}
