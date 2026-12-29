import CryptoKit
import SwiftUI
import SwiftData
import UniformTypeIdentifiers

private struct RecoveryFile: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    let bytes: Data
    init(_ bytes: Data) { self.bytes = bytes }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        bytes = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

struct LocalSnapshot: Codable {
    struct Entry: Codable, Hashable {
        let created: Date
        let category, note: String
        let amount: Int
        let sourceID: String?
        let tags: [String]?
        var draftSyncID: UUID?
        var logSyncID: UUID?
        var legacyEntry: Entry {
            var copy = self
            copy.draftSyncID = nil
            copy.logSyncID = nil
            return copy
        }
        init(_ row: DailyRecord) {
            created = row.created
            category = row.category
            note = row.note
            amount = row.amount
            sourceID = row.sourceID
            tags = row.documentTags
            draftSyncID = row.draftSyncID
            logSyncID = row.logSyncID
        }
    }
    let vault: NativeVaultSnapshot
    let entries: [Entry]
    let extras: RecoveryExtras?
    static let purpose = Data("Compass native local recovery v1".utf8)
    static let maxSize = 20_000_000
    static func key() throws -> SymmetricKey {
        guard let encoded = CompassKeychain.readRecoveryKey(), let bytes = Data(base64Encoded: encoded), bytes.count == 32 else {
            throw NSError(domain: "Recovery",code: 1,userInfo: [NSLocalizedDescriptionKey:"Create or import a recovery key in Encrypted sync first."])
        }
        return SymmetricKey(data: bytes)
    }
    static func open(_ data: Data,temporaryKey:String = "") throws -> LocalSnapshot {
        guard data.count <= maxSize else { throw CocoaError(.fileReadTooLarge) }
        let secret:SymmetricKey
        if temporaryKey.isEmpty { secret = try key() }
        else {
            guard let bytes = Data(base64Encoded:temporaryKey.trimmingCharacters(in:.whitespacesAndNewlines)), bytes.count == 32 else {
                throw VaultProblem("Enter the original 32-byte recovery key for this file.")
            }
            secret = SymmetricKey(data:bytes)
        }
        let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: data),using: secret,authenticating: purpose)
        let snapshot = try JSONDecoder().decode(Self.self,from: plain)
        guard snapshot.vault.version == 1, snapshot.entries.allSatisfy({ (-1_000_000_000...1_000_000_000).contains($0.amount) }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
        guard Set(snapshot.vault.tasks.map(\.id)).count == snapshot.vault.tasks.count,
              Set(snapshot.vault.goals.map(\.id)).count == snapshot.vault.goals.count,
              Set(snapshot.vault.memories.map(\.id)).count == snapshot.vault.memories.count else {
            throw VaultProblem("Duplicate core record IDs. Restore stopped before saving any changes.")
        }
        guard ReliabilityPolicy.duplicates(snapshot.entries.compactMap(\.draftSyncID)) == 0,
              ReliabilityPolicy.duplicates(snapshot.entries.compactMap(\.logSyncID)) == 0 else {
            throw VaultProblem("Duplicate synchronized entry IDs. Restore stopped before changing local records.")
        }
        try snapshot.extras?.validate()
        return snapshot
    }
    static func export(_ db: ModelContext) throws -> Data {
        let tasks = try db.fetch(FetchDescriptor<CompassTask>()).map {
            NativeTaskRecord(id: $0.id,title: $0.title,dueDate: $0.dueDate,isComplete: $0.isComplete,createdAt: $0.createdAt,updatedAt: $0.updatedAt)
        }
        let goals = try db.fetch(FetchDescriptor<CompassGoal>()).map {
            NativeGoalRecord(id: $0.id,title: $0.title,detail: $0.detail,isComplete: $0.isComplete,createdAt: $0.createdAt,updatedAt: $0.updatedAt)
        }
        let memories = try db.fetch(FetchDescriptor<CompassMemory>()).map {
            NativeMemoryRecord(id: $0.id,title: $0.title,content: $0.content,createdAt: $0.createdAt,updatedAt: $0.updatedAt)
        }
        let entries = try db.fetch(FetchDescriptor<DailyRecord>()).map(Entry.init)
        let vault = NativeVaultSnapshot(version: 1, exportedAt: .now, tasks: tasks, goals: goals, memories: memories)
        let data = try JSONEncoder().encode(Self(vault: vault, entries: entries, extras: try RecoveryExtras(db)))
        guard data.count < maxSize - 28, let sealed = try AES.GCM.seal(data,using: key(),authenticating: purpose).combined else {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        _ = try open(sealed)
        return sealed
    }
    func restore(_ container: ModelContainer, resume: Bool) throws -> Int {
        let db = ModelContext(container)
        db.autosaveEnabled = false
        var tasks = Set(try db.fetch(FetchDescriptor<CompassTask>()).map(\.id))
        var goals = Set(try db.fetch(FetchDescriptor<CompassGoal>()).map(\.id))
        var memories = Set(try db.fetch(FetchDescriptor<CompassMemory>()).map(\.id))
        let rows = try db.fetch(FetchDescriptor<DailyRecord>())
        var history = Dictionary(grouping: rows, by: { Entry($0).legacyEntry }).mapValues { $0.count }
        let existingSources = Set(rows.compactMap(\.sourceID))
        var restoredLogs = Set(rows.compactMap(\.logSyncID))
        var restoredDrafts = Set(rows.compactMap(\.draftSyncID))
        var count = 0
        for t in vault.tasks where tasks.insert(t.id).inserted {
            db.insert(CompassTask(id:t.id,title:t.title,dueDate:t.dueDate,isComplete:t.isComplete,createdAt:t.createdAt,updatedAt:t.updatedAt))
            count += 1
        }
        for g in vault.goals where goals.insert(g.id).inserted {
            db.insert(CompassGoal(id:g.id,title:g.title,detail:g.detail,isComplete:g.isComplete,createdAt:g.createdAt,updatedAt:g.updatedAt))
            count += 1
        }
        var recoveredMemoryIDs = Set<UUID>()
        for m in vault.memories where memories.insert(m.id).inserted {
            recoveredMemoryIDs.insert(m.id)
            db.insert(CompassMemory(id:m.id,title:m.title,content:m.content,createdAt:m.createdAt,updatedAt:m.updatedAt))
            count += 1
        }
        for r in entries {
            if r.draftSyncID == nil, r.logSyncID == nil, history[r, default: 0] > 0 { history[r, default: 0] -= 1; continue }
            if let key = r.sourceID, existingSources.contains(key) { continue }
            if r.category == "Draft", let id = r.draftSyncID, !restoredDrafts.insert(id).inserted { continue }
            let row = DailyRecord(r.category,r.note,r.amount)
            if let id = r.logSyncID, VaultLogGroup.group(for:r.category,sourceID:r.sourceID) != nil {
                guard restoredLogs.insert(id).inserted else { continue }
                row.logSyncID = id
            }
            if r.category == "Draft" { row.draftSyncID = r.draftSyncID }
            row.created = r.created
            row.documentTags = r.tags
            if row.category == "Specialist schedule", [0,1,7].contains(row.amount) { row.amount = -1 - row.amount }
            row.sourceID = r.sourceID
            db.insert(row)
            count += 1
        }
        if let extras { count += try extras.insertMissing(in: db, tasks: tasks, goals: goals, resume: resume) }
        try VaultDisk.invalidateGrants(recoveredMemoryIDs)
        try db.save()
        return count
    }
}

struct LocalRecovery: View {
    @Environment(\.modelContext) private var db
    @State private var file: RecoveryFile?
    @State private var preview: LocalSnapshot?
    @State private var exporting = false
    @State private var choosing = false
    @State private var resume = false
    @State private var temporaryKey = ""
    @Environment(\.scenePhase) private var scenePhase
    @State private var message = ""
    var body: some View {
        Form {
            NavigationLink("Check storage integrity") { StorageAudit() }
            NavigationLink("Sealed personal notes") { SealedNotebook() }
            RecoveryRotationPanel(preview:$preview)
            Section("Offline encrypted copy") {
                Text("Includes tasks, goals, memories, daily log, saved chats and Studio drafts. Also includes bills, habits, task plans, routines, goal metrics, learning cards and projects. Excludes file attachments, credentials and preferences. Limit 20 MB.")
                Text("Keep a separate copy of your recovery key before changing phones. Both export and restore use the key in Encrypted sync.")
                Button("Verify and export to Files") {
                    do {
                        if db.hasChanges { try db.save() }
                        file = RecoveryFile(try LocalSnapshot.export(db))
                        exporting = true
                    } catch { message = error.localizedDescription }
                }
                SecureField("Original key for an older backup (optional)",text:$temporaryKey)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                Text("An entered key is used only to open the selected file. This does not replace your current key. Leave blank to use the saved key.").font(.caption)
                Button("Check a saved copy") { preview = nil; resume = false; choosing = true }
                Text(message)
            }
            if let preview {
                Section(preview.vault.exportedAt.formatted()) {
                    Text("\(preview.vault.tasks.count) tasks, \(preview.vault.goals.count) goals, \(preview.vault.memories.count) memories and \(preview.entries.count) log entries.")
                    if let extras = preview.extras {
                        Text("\(extras.bills.count) bills, \(extras.habits.count) habits, \(extras.plans.count) task plans and \(extras.routines.count) routines.")
                        Text("\(extras.metrics?.count ?? 0) goal metrics, \(extras.cards?.count ?? 0) learning cards and \(extras.projects?.count ?? 0) projects.")
                        Text("Cards match by question and answer. Projects match by name, date and shoot type. Existing matches retain their current progress.").font(.caption)
                        if !extras.routines.isEmpty {
                            Toggle("Resume previously active routines", isOn: $resume)
                            Text("Restored routines start paused unless enabled. Overdue active routines may create tasks on unlock. Missing prerequisite tasks keep routines waiting until you change their requirements.").font(.caption)
                        }
                    }
                    Text("Existing IDs are skipped. Edited log entries may appear twice. Missing prerequisites stay blocked until repaired in Progress. Circular links are skipped.")
                    Button("Restore missing records") {
                        do {
                            try db.save()
                            message = "Added \(try preview.restore(db.container, resume: resume)) records."
                            self.preview = nil
                        } catch { message = error.localizedDescription }
                    }
                    Button("Discard preview") { self.preview = nil }
                }
            }
        }.navigationTitle("Local recovery")
        .onChange(of:scenePhase) { _,phase in if phase == .background { temporaryKey = ""; preview = nil; resume = false } }
        .onChange(of:preview?.vault.exportedAt) { _,_ in resume = false }
        .onDisappear { if !choosing { temporaryKey = "" } }
        .fileExporter(isPresented: $exporting,document: file,contentType: .data,defaultFilename: "Compass.compass") { result in
            defer { file = nil }
            do { _ = try result.get(); message = "Exported. Check the saved copy before relying on it." }
            catch { message = error.localizedDescription }
        }
        .fileImporter(isPresented: $choosing,allowedContentTypes: [.data]) { result in
            defer { temporaryKey = "" }
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let handle = try FileHandle(forReadingFrom:url)
                defer { try? handle.close() }
                preview = try LocalSnapshot.open(handle.read(upToCount: LocalSnapshot.maxSize + 1) ?? Data(),temporaryKey:temporaryKey)
                message = "Verified. No data changed."
            } catch { message = "Check the file and recovery key. " + error.localizedDescription }
        }
    }
}
