import Foundation
import SwiftData
import CryptoKit

struct VaultProblem: LocalizedError {
    let errorDescription: String?
    init(_ detail: String) { errorDescription = detail }
}

enum VaultItem: Codable, Equatable {
    case task(NativeTaskRecord)
    case goal(NativeGoalRecord)
    case memory(NativeMemoryRecord)
    case draft(NativeDraftRecord)
    case log(VaultLogEntry)

    var key: String {
        switch self {
        case .task(let row): return "task:" + row.id.uuidString
        case .goal(let row): return "goal:" + row.id.uuidString
        case .log(let entry): return entry.key
        case .draft(let row): return "draft:" + row.id.uuidString
        case .memory(let row): return "memory:" + row.id.uuidString
        }
    }

    var summary: String {
        switch self {
        case .log(let entry):
            let amount = entry.group == .cash
                ? (Decimal(entry.amount) / 100).formatted(.currency(code:"USD"))
                : (entry.amount == 0 ? "" : entry.amount.formatted())
            return entry.category + " • " + entry.created.formatted() + "\n" + amount + "\n" + entry.note
        case .draft(let row):
            return "Studio draft • " + row.created.formatted() + "\n" + (row.tags ?? []).joined(separator:", ") + "\n" + row.text
        case .task(let row):
            return "Task • " + row.title + "\n" + (row.isComplete ? "Complete" : "Open") +
                " • Due " + row.dueDate.formatted() + "\nUpdated " + row.updatedAt.formatted()
        case .goal(let row):
            return "Goal • " + row.title + "\n" + row.detail + "\n" +
                (row.isComplete ? "Complete" : "Open") + " • Updated " + row.updatedAt.formatted()
        case .memory(let row):
            return "Memory • " + row.title + "\n" + row.content + "\nUpdated " + row.updatedAt.formatted()
        }
    }

    func restoreCopy(to container: ModelContainer) throws {
        let context = ModelContext(container)
        let prefix = "Recovered • "
        switch self {
        case .task(let row):
            context.insert(CompassTask(title: prefix + row.title, dueDate: row.dueDate, isComplete: row.isComplete))
        case .goal(let row):
            context.insert(CompassGoal(title: prefix + row.title, detail: row.detail, isComplete: row.isComplete))
        case .log(let entry):
            guard entry.valid else { throw VaultProblem("Invalid daily log copy.") }
            let copy = DailyRecord(entry.category,prefix + entry.note,entry.amount)
            copy.created = entry.created
            context.insert(copy)
        case .draft(let row):
            let copy = DailyRecord("Draft",prefix + row.text,0)
            copy.documentTags = row.tags
            context.insert(copy)
        case .memory(let row):
            context.insert(CompassMemory(title: prefix + row.title, content: row.content))
        }
        try context.save()
    }
}

struct VaultConflict: Identifiable, Codable {
    let id: String
    let phone: VaultItem?
    let cloud: VaultItem?
    var isDeletion: Bool { phone == nil || cloud == nil }
}

struct VaultReview {
    let binding: String
    let revision: Int
    let phone: [String: VaultItem]
    let cloud: [String: VaultItem]
    let removed: Set<String>
    let conflicts: [VaultConflict]
    let includesDrafts: Bool
    let preservedDrafts: [NativeDraftRecord]
    let logGroups: Set<VaultLogGroup>
    let preservedLogs: [VaultLogEntry]

    init(binding: String, revision: Int, phone: [String: VaultItem], cloud: [String: VaultItem],
         removed: Set<String>, known: Set<String>, includesDrafts: Bool = false,
         preservedDrafts: [NativeDraftRecord] = [], logGroups: Set<VaultLogGroup> = [],
         preservedLogs: [VaultLogEntry] = []) {
        self.logGroups = logGroups
        self.preservedLogs = preservedLogs
        self.includesDrafts = includesDrafts
        self.preservedDrafts = preservedDrafts
        self.binding = binding
        self.revision = revision
        self.phone = phone
        self.cloud = cloud
        self.removed = removed
        let keys = Set(phone.keys).union(cloud.keys)
        conflicts = keys.sorted().compactMap { key -> VaultConflict? in
            let lhs = phone[key], rhs = cloud[key]
            // A first-seen record is additive. Never infer a deletion from an
            // empty store on a new device without a prior baseline or marker.
            guard VaultSyncPolicy.requiresReview(phone:lhs, cloud:rhs, known:known.contains(key),
                                                  removed:removed.contains(key)) else { return nil }
            return VaultConflict(id: key, phone: lhs, cloud: rhs)
        }
    }

    enum Choice: String { case phone, cloud }

    func resolve(_ choices: [String: Choice], allowRemoval: Bool) throws -> ([String: VaultItem], Set<String>) {
        var items = phone.merging(cloud) { left, _ in left }
        var tombstones = removed
        for conflict in conflicts {
            guard let choice = choices[conflict.id] else { throw VaultProblem("Choose a version for every record.") }
            let selected = choice == .phone ? conflict.phone : conflict.cloud
            if selected == nil {
                guard allowRemoval else { throw VaultProblem("Allow deletions or keep the remaining record.") }
                tombstones.insert(conflict.id)
            }
            items[conflict.id] = selected
        }
        tombstones.subtract(items.keys)
        return (items, tombstones)
    }
}

// The baseline and conflict copies never leave the device. Separate authenticated
// data binds each file to its purpose and to the selected connection.
struct VaultDisk {
    let binding: String
    let key: SymmetricKey

    static func invalidateGrants(_ ids: Set<UUID>) throws {
        guard !ids.isEmpty, let saved = UserDefaults.standard.data(forKey: "friday.grants.v1") else { return }
        let grants = MemoryAllowance.list(saved).filter { !ids.contains($0.id) }
        UserDefaults.standard.set(try JSONEncoder().encode(grants), forKey: "friday.grants.v1")
    }

    // Recovery copies remain accessible offline if the owner token expires.
    static func recovery(temporaryKey:String = "") throws -> VaultDisk {
        let supplied = temporaryKey.trimmingCharacters(in:.whitespacesAndNewlines)
        guard let encoded = supplied.isEmpty ? CompassKeychain.readRecoveryKey() : supplied,
              let data = Data(base64Encoded: encoded), data.count == 32 else {
            throw VaultProblem("Import your recovery key to open conflict copies.")
        }
        let hash = SHA256.hash(data: Data("Compass checkpoints:".utf8) + data)
        let name = hash.map { String(format: "%02x", $0) }.joined()
        return VaultDisk(binding: "recovery-" + name, key: SymmetricKey(data: data))
    }

    private func directory() throws -> URL {
        let root = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        var url = root.appendingPathComponent("Vault-" + binding, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        var flags = URLResourceValues()
        flags.isExcludedFromBackup = true
        try url.setResourceValues(flags)
        return url
    }

    func save<T: Encodable>(_ value: T, name: String) throws {
        let aad = Data(("Compass local sync v1:" + binding + ":" + name).utf8)
        let data = try JSONEncoder().encode(value)
        guard let sealed = try AES.GCM.seal(data, using: key, authenticating: aad).combined else {
            throw VaultProblem("Cannot protect the sync checkpoint.")
        }
        let url = try directory().appendingPathComponent(name)
        try sealed.write(to: url, options: [.atomic, .completeFileProtection])
        let persisted = try Data(contentsOf:url)
        guard persisted == sealed,
              try AES.GCM.open(AES.GCM.SealedBox(combined:persisted),using:key,authenticating:aad) == data
        else { throw VaultProblem("Checkpoint verification failed.") }
    }

    func read<T: Decodable>(_ type: T.Type, name: String) throws -> T {
        let url = try directory().appendingPathComponent(name)
        let aad = Data(("Compass local sync v1:" + binding + ":" + name).utf8)
        let box = try AES.GCM.SealedBox(combined: Data(contentsOf: url))
        return try JSONDecoder().decode(type, from: AES.GCM.open(box, using: key, authenticating: aad))
    }

    func known() throws -> Set<String> {
        let entries = try FileManager.default.contentsOfDirectory(atPath: directory().path)
        guard entries.contains("baseline") else { return [] }
        return try read(Set<String>.self, name: "baseline")
    }

    struct Checkpoint: Codable {
        let date: Date
        let revision: Int
        let conflicts: [VaultConflict]
    }

    func checkpoints() throws -> [String] {
        let paths = try FileManager.default.contentsOfDirectory(atPath: directory().path)
        return paths.filter { $0.hasPrefix("review-") }.sorted(by: >)
    }

    func removeCheckpoint(_ name: String) throws {
        guard try checkpoints().contains(name) else { throw CocoaError(.fileReadNoSuchFile) }
        try FileManager.default.removeItem(at: directory().appendingPathComponent(name))
    }
}
