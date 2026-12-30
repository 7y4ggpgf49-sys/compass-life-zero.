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
        var amount: Int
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
    var interview:LifeInterview? = nil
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
    static func capture(_ db: ModelContext) throws -> Self {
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
        return Self(vault:vault,entries:entries,extras:try RecoveryExtras(db))
    }
    static func export(_ db: ModelContext,interview:LifeInterview? = nil) throws -> Data {
        var snapshot = try capture(db)
        snapshot.interview = try interview?.portable()
        let data = try JSONEncoder().encode(snapshot)
        guard data.count < maxSize - 28, let sealed = try AES.GCM.seal(data,using: key(),authenticating: purpose).combined else {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        _ = try open(sealed)
        return sealed
    }
    func restore(_ container: ModelContainer, resume: Bool) throws -> Int {
        try insertRecords(container,resume:resume,rehearsal:false)
    }
    private func insertRecords(_ container: ModelContainer, resume: Bool, rehearsal: Bool) throws -> Int {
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
            row.amount = RecoveryComparison.scheduleAmount(row.category,row.amount)
            row.sourceID = r.sourceID
            db.insert(row)
            count += 1
        }
        if let extras { count += try extras.insertMissing(in: db, tasks: tasks, goals: goals, resume: resume) }
        if !rehearsal { try VaultDisk.invalidateGrants(recoveredMemoryIDs) }
        try db.save()
        return count
    }
}

struct LocalRecovery: View {
    @Environment(\.modelContext) private var db
    @State private var file: RecoveryFile?
    @State private var preview: LocalSnapshot?
    @State private var exporting = false
    @State private var includeInterview = false
    @State private var choosing = false
    @State private var resume = false
    @State private var temporaryKey = ""
    @Environment(\.scenePhase) private var scenePhase
    @State private var message = ""
    var body: some View {
        CompassForm {
            NavigationLink("Check storage integrity") { StorageAudit() }
            NavigationLink("Sealed personal notes") { SealedNotebook() }
            RecoveryRotationPanel(preview:$preview)
            Section("Offline encrypted copy") {
                Text("Includes tasks, goals, memories, daily log, saved chats and Studio drafts. Also includes bills, habits, task plans, routines, goal metrics, learning cards and projects. Excludes file attachments, credentials and preferences. Limit 20 MB.")
                Text("Keep a separate copy of your recovery key before changing phones. Both export and restore use the key in Encrypted sync.")
                Toggle("Include Life Setup answers and current place",isOn:$includeInterview)
                Text("Manual export only. Excludes unfinished text, undo history and permissions.").font(.caption)
                Button("Verify and export to Files") {
                    do {
                        if db.hasChanges { try db.save() }
                        let extras = includeInterview ? try LifeStorage.read() : nil
                        file = RecoveryFile(try LocalSnapshot.export(db,interview:extras))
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
                    if let interview = preview.interview {
                        Text("Life Setup · \(interview.answers.count) fields. Restore separately before closing the preview. No workspace actions will run.")
                        Button("Restore interview only if none exists") {
                            do {
                                _ = try LifeStorage.commit(interview.portable(),expected:nil)
                                message = "Interview restored. Open Friday Life Setup to review."
                            } catch LifeIssue.stale { message = "An interview already exists. Nothing replaced." }
                            catch { message = error.localizedDescription }
                        }
                    }
                    RecoveryRehearsal(snapshot:preview,resume:resume)
                    Text("Existing IDs are skipped. Edited log entries may appear twice. Missing prerequisites stay blocked until repaired in Progress. Circular links stop the import.")
                    Button("Restore missing records") {
                        do {
                            try db.save()
                            let count = try preview.restore(db.container,resume:resume)
                            message = preview.readBack(db.container,resume:resume,added:count)
                            self.preview = nil
                        } catch { message = error.localizedDescription }
                    }
                    Button("Discard preview") { self.preview = nil }
                }
            }
        }.pageIdentity("LocalRecovery").navigationTitle("Local recovery")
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

extension LocalSnapshot {
    /// Exercise the production insertion logic with autosave off and no grant
    /// invalidations. A fresh context checks what actually survived the save.
    @MainActor func rehearsal(resume:Bool) throws -> String {
        let test = try ModelContainer(for: CompassTask.self, CompassGoal.self, CompassMemory.self,
            DailyRecord.self, TaskPlan.self, DailyHabit.self, CompassBill.self, CompassRoutine.self,
            GoalMetric.self, LearningCard.self, CompassProject.self,
            configurations:ModelConfiguration(isStoredInMemoryOnly:true))
        _ = try insertRecords(test,resume:resume,rehearsal:true)
        return try compare(test,resume:resume,isolated:true)
    }

    func readBack(_ container:ModelContainer,resume:Bool,added:Int) -> String {
        let prefix = "Added \(added) records. "
        do { return prefix + (try compare(container,resume:resume,isolated:false)) }
        catch { return prefix + "Could not verify the saved data. Keep the original backup." }
    }

    private func compare(_ container:ModelContainer,resume:Bool,isolated:Bool) throws -> String {
        let actual = try Self.capture(ModelContext(container))
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        var mismatches = [String]()
        var total = 0
        func check<Row:Encodable>(_ label:String,_ before:[Row],_ after:[Row]) throws {
            func fingerprint(_ item:Row) throws -> Data {
                Data(SHA256.hash(data:try encoder.encode(item)))
            }
            let missing = try RecoveryComparison.missing(before.map(fingerprint),among:after.map(fingerprint))
            total += before.count
            if missing > 0 || (isolated && before.count != after.count) {
                mismatches.append("\(label) (\(before.count - missing)/\(before.count) matched)")
            }
        }
        try check("Tasks",vault.tasks,actual.vault.tasks)
        try check("Goals",vault.goals,actual.vault.goals)
        try check("Memories",vault.memories,actual.vault.memories)
        var expected = entries
        for index in expected.indices {
            let row = expected[index]
            expected[index].amount = RecoveryComparison.scheduleAmount(row.category,row.amount)
        }
        try check("Entries",expected,actual.entries)
        try check("Bills",extras?.bills ?? [],actual.extras?.bills ?? [])
        var habits = extras?.habits ?? []
        for index in habits.indices where habits[index].area == nil { habits[index].area = "Discipline" }
        try check("Habits",habits,actual.extras?.habits ?? [])
        try check("Plans",extras?.plans ?? [],actual.extras?.plans ?? [])
        var routines = extras?.routines ?? []
        if !resume { for index in routines.indices { routines[index].paused = true } }
        try check("Routines",routines,actual.extras?.routines ?? [])
        try check("Metrics",extras?.metrics ?? [],actual.extras?.metrics ?? [])
        try check("Cards",extras?.cards ?? [],actual.extras?.cards ?? [])
        try check("Projects",extras?.projects ?? [],actual.extras?.projects ?? [])
        if mismatches.isEmpty { return "All \(total) backup records matched after applying safety settings." }
        let reason = isolated ? "Some records could not be reproduced." : "Existing versions were kept."
        return "\(reason) Check " + mismatches.joined(separator:", ") + ". Keep the original backup."
    }
}

struct RecoveryRehearsal: View {
    let snapshot:LocalSnapshot
    let resume:Bool
    @State private var result = ""
    @State private var busy = false
    @State private var runID = UUID()
    var body:some View {
        Button("Test a complete restore in memory") {
            busy = true
            result = ""
            let id = UUID()
            runID = id
            let copy = snapshot, mode = resume
            Task { @MainActor in
                await Task.yield()
                guard runID == id else { return }
                do { result = try copy.rehearsal(resume:mode) }
                catch { result = "Test restore failed. " + error.localizedDescription }
                busy = false
            }
        }.disabled(busy)
        if busy { ProgressView() }
        if !result.isEmpty { Text(result) }
        Text("The test writes to an empty temporary database and checks every saved field. No actions run. Sealed notes are compared as ciphertext and still need their original key.").font(.caption)
            .onChange(of:resume) { _,_ in clear() }
            .onChange(of:snapshot.vault.exportedAt) { _,_ in clear() }
            .onDisappear { clear() }
    }
    private func clear() { runID = UUID(); result = ""; busy = false }
}
