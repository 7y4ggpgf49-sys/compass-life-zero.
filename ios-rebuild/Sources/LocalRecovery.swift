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

private struct LocalSnapshot: Codable {
    struct Entry: Codable, Hashable {
        let created: Date
        let category, note: String
        let amount: Int
        let sourceID: String?
        init(_ row: DailyRecord) {
            created = row.created
            category = row.category
            note = row.note
            amount = row.amount
            sourceID = row.sourceID
        }
    }
    let vault: NativeVaultSnapshot
    let entries: [Entry]
    static let purpose = Data("Compass native local recovery v1".utf8)
    static let maxSize = 20_000_000
    static func key() throws -> SymmetricKey {
        guard let encoded = CompassKeychain.readRecoveryKey(), let bytes = Data(base64Encoded: encoded), bytes.count == 32 else {
            throw NSError(domain: "Recovery",code: 1,userInfo: [NSLocalizedDescriptionKey:"Create or import a recovery key in Encrypted sync first."])
        }
        return SymmetricKey(data: bytes)
    }
    static func open(_ data: Data) throws -> LocalSnapshot {
        guard data.count <= maxSize else { throw CocoaError(.fileReadTooLarge) }
        let plain = try AES.GCM.open(AES.GCM.SealedBox(combined: data),using: key(),authenticating: purpose)
        let snapshot = try JSONDecoder().decode(Self.self,from: plain)
        guard snapshot.vault.version == 1, snapshot.entries.allSatisfy({ (-1_000_000_000...1_000_000_000).contains($0.amount) }) else {
            throw CocoaError(.fileReadCorruptFile)
        }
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
        let data = try JSONEncoder().encode(Self(vault: vault,entries: entries))
        guard data.count < maxSize - 28, let sealed = try AES.GCM.seal(data,using: key(),authenticating: purpose).combined else {
            throw CocoaError(.fileWriteOutOfSpace)
        }
        _ = try open(sealed)
        return sealed
    }
    func restore(_ container: ModelContainer) throws -> Int {
        let db = ModelContext(container)
        db.autosaveEnabled = false
        var tasks = Set(try db.fetch(FetchDescriptor<CompassTask>()).map(\.id))
        var goals = Set(try db.fetch(FetchDescriptor<CompassGoal>()).map(\.id))
        var memories = Set(try db.fetch(FetchDescriptor<CompassMemory>()).map(\.id))
        let rows = try db.fetch(FetchDescriptor<DailyRecord>())
        var history = Set(rows.map(Entry.init))
        var web = Set(rows.compactMap(\.sourceID))
        var count = 0
        for t in vault.tasks where tasks.insert(t.id).inserted {
            db.insert(CompassTask(id:t.id,title:t.title,dueDate:t.dueDate,isComplete:t.isComplete,createdAt:t.createdAt,updatedAt:t.updatedAt))
            count += 1
        }
        for g in vault.goals where goals.insert(g.id).inserted {
            db.insert(CompassGoal(id:g.id,title:g.title,detail:g.detail,isComplete:g.isComplete,createdAt:g.createdAt,updatedAt:g.updatedAt))
            count += 1
        }
        for m in vault.memories where memories.insert(m.id).inserted {
            db.insert(CompassMemory(id:m.id,title:m.title,content:m.content,createdAt:m.createdAt,updatedAt:m.updatedAt))
            count += 1
        }
        for r in entries where history.insert(r).inserted {
            if let key = r.sourceID, !web.insert(key).inserted { continue }
            let row = DailyRecord(r.category,r.note,r.amount)
            row.created = r.created
            row.sourceID = r.sourceID
            db.insert(row)
            count += 1
        }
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
    @State private var message = ""
    var body: some View {
        Form {
            Section("Offline encrypted copy") {
                Text("Includes tasks, goals, memories, daily log, saved chats and Studio drafts. Excludes bill schedules, habit and dependency settings, attachments, credentials and preferences. Limit 20 MB.")
                Text("Keep a separate copy of your recovery key before changing phones. Both export and restore use the key in Encrypted sync.")
                Button("Verify and export to Files") {
                    do {
                        file = RecoveryFile(try LocalSnapshot.export(db))
                        exporting = true
                    } catch { message = error.localizedDescription }
                }
                Button("Check a saved copy") { preview = nil; choosing = true }
                Text(message)
            }
            if let preview {
                Section(preview.vault.exportedAt.formatted()) {
                    Text("\(preview.vault.tasks.count) tasks, \(preview.vault.goals.count) goals, \(preview.vault.memories.count) memories and \(preview.entries.count) log entries.")
                    Text("Existing task, goal and memory IDs are skipped. Edited log entries may appear twice.")
                    Button("Restore missing records") {
                        do {
                            message = "Added \(try preview.restore(db.container)) records."
                            self.preview = nil
                        } catch { message = error.localizedDescription }
                    }
                    Button("Discard preview") { self.preview = nil }
                }
            }
        }.navigationTitle("Local recovery")
        .fileExporter(isPresented: $exporting,document: file,contentType: .data,defaultFilename: "Compass.compass") { result in
            defer { file = nil }
            do { _ = try result.get(); message = "Exported. Check the saved copy before relying on it." }
            catch { message = error.localizedDescription }
        }
        .fileImporter(isPresented: $choosing,allowedContentTypes: [.data]) { result in
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let handle = try FileHandle(forReadingFrom:url)
                defer { try? handle.close() }
                preview = try LocalSnapshot.open(handle.read(upToCount: LocalSnapshot.maxSize + 1) ?? Data())
                message = "Verified. No data changed."
            } catch { message = "Check the file and recovery key. " + error.localizedDescription }
        }
    }
}
