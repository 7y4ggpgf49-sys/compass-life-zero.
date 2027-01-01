import Foundation

enum VaultSyncPolicy {
    static let intervals = [0, 2, 5, 15, 30]

    static func mayRefresh(enabled:Bool, inBackground:Bool, protectedData:Bool,
                           unlockedView:Bool, pendingReview:Bool, queued:Bool) -> Bool {
        enabled && inBackground && protectedData && !unlockedView && !pendingReview && !queued
    }

    static func due(minutes: Int, lastSync: Date?, lastAttempt: Date?, now: Date) -> Bool {
        guard minutes > 0, intervals.contains(minutes) else { return false }
        return [lastSync, lastAttempt].compactMap { $0 }.allSatisfy {
            now.timeIntervalSince($0) >= TimeInterval(minutes) * 60
        }
    }

    static func requiresReview<Item: Equatable>(phone: Item?, cloud: Item?, known: Bool, removed: Bool) -> Bool {
        phone != cloud && ((phone != nil && cloud != nil) || known || removed)
    }

    static func validCode(_ code: String) -> Bool {
        (6...10).contains(code.utf8.count) && code.utf8.allSatisfy { (48...57).contains($0) }
    }
}

// Explicit allowlist. Imported records with a source ID, chat archives, automation
// metadata, and newly introduced categories cannot opt themselves into sync.
enum VaultLogGroup: String, CaseIterable {
    case journal, notes, focus, cash, wellness

    var categories: [String] {
        switch self {
        case .journal: return ["Journal"]
        case .notes: return ["Knowledge", "Projects", "Decisions"]
        case .focus: return ["Work (min)", "Learning (min)"]
        case .cash: return ["Income", "Expense"]
        case .wellness: return ["Sleep (min)", "Training (min)", "Water (oz)", "Protein (g)", "Calories", "Mood (1–10)"]
        }
    }

    static func group(for category: String, sourceID: String? = nil) -> Self? {
        guard sourceID == nil else { return nil }
        return allCases.first { $0.categories.contains(category) }
    }

    var keyPrefix: String { "log:" + rawValue + ":" }

    static func preserve(_ key: String, enabled: Set<Self>) -> Bool {
        allCases.contains { key.hasPrefix($0.keyPrefix) && !enabled.contains($0) }
    }
}

struct VaultLogEntry: Codable, Equatable {
    let id: UUID
    let created: Date
    let category: String
    let note: String
    let amount: Int

    // Legacy backups and CSV imports may exist on both devices before either
    // acquired sync IDs. Match only identical entries at vault date precision.
    struct Signature: Hashable {
        let second: Double
        let category, note: String
        let amount: Int

        init(created:Date, category:String, note:String, amount:Int) {
            second = created.timeIntervalSince1970.rounded(.down)
            self.category = category
            self.note = note
            self.amount = amount
        }
    }

    struct Unclaimed {
        private var entries: [Signature:[UUID]] = [:]

        init(cloud: [VaultLogEntry], known: Set<String>, local: Set<UUID>) {
            for item in cloud where !known.contains(item.key) && !local.contains(item.id) {
                let signature = Signature(created:item.created,category:item.category,note:item.note,amount:item.amount)
                entries[signature,default:[]].append(item.id)
            }
        }

        mutating func claim(_ signature: Signature) -> UUID? {
            entries[signature]?.popLast()
        }
    }

    var group: VaultLogGroup? { VaultLogGroup.group(for:category) }
    var key: String { (group?.keyPrefix ?? "invalid:") + id.uuidString }
    var valid: Bool {
        guard let group, note.utf8.count <= 500_000 else { return false }
        switch group {
        case .journal, .notes: return amount == 0
        case .cash: return (0...1_000_000_000).contains(amount)
        case .wellness where category == "Mood (1–10)": return (1...10).contains(amount)
        case .wellness, .focus: return (0...10_000_000).contains(amount)
        }
    }

    static func validSnapshot(version: Int, hasDrafts: Bool, logs: [Self]?) -> Bool {
        switch version {
        case 1: return !hasDrafts && logs == nil
        case 2: return hasDrafts && logs == nil
        case 3:
            guard let logs, logs.count <= 50_000 else { return false }
            return logs.allSatisfy(\.valid) && Set(logs.map(\.id)).count == logs.count
        default: return false
        }
    }

    func included(in groups: Set<VaultLogGroup>) -> Bool {
        guard let group else { return false }
        return groups.contains(group)
    }
}

/// Count each occurrence independently. A duplicated row cannot hide a missing
/// row and SwiftData may return the same collection in a different order.
enum RecoveryComparison {
    static func missing<T:Hashable>(_ expected:[T],among actual:[T]) -> Int {
        var counts = [T:Int]()
        for item in actual { counts[item,default:0] += 1 }
        var missing = 0
        for item in expected {
            if let count = counts[item], count > 0 { counts[item] = count - 1 }
            else { missing += 1 }
        }
        return missing
    }

    static func scheduleAmount(_ category:String,_ amount:Int) -> Int {
        category == "Specialist schedule" && [0,1,7].contains(amount) ? -1 - amount : amount
    }
}
