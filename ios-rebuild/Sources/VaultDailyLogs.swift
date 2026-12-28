import Foundation
import SwiftData

@MainActor
enum VaultDailyLogs {
    private static func eligible(_ context: ModelContext, groups: Set<VaultLogGroup>) throws -> [DailyRecord] {
        let query = FetchDescriptor<DailyRecord>(predicate: #Predicate { $0.sourceID == nil })
        return try context.fetch(query).filter { row in
            guard let group = VaultLogGroup.group(for:row.category, sourceID:row.sourceID) else { return false }
            return groups.contains(group)
        }
    }

    static func local(_ context: ModelContext, groups: Set<VaultLogGroup>, allocate: Bool,
                      cloud: [VaultLogEntry], known: Set<String>) throws -> [VaultLogEntry] {
        let rows = try eligible(context,groups:groups)
        var pool = VaultLogEntry.Unclaimed(cloud:cloud,known:known,local:Set(rows.compactMap(\.logSyncID)))
        var assigned = false
        var records = [VaultLogEntry]()
        for row in rows {
            if row.logSyncID == nil && allocate {
                let signature = VaultLogEntry.Signature(created:row.created,category:row.category,note:row.note,amount:row.amount)
                row.logSyncID = pool.claim(signature) ?? UUID()
                assigned = true
            }
            guard let id = row.logSyncID else {
                throw VaultProblem("Daily log changed during sync. Check again.")
            }
            records.append(VaultLogEntry(id:id,created:row.created,category:row.category,note:row.note,amount:row.amount))
        }
        if assigned { try context.save() }
        return records
    }

    static func apply(_ snapshot: NativeVaultSnapshot, groups: Set<VaultLogGroup>, context: ModelContext,
                      unchanged: [String:VaultItem]) throws {
        let rows = try eligible(context,groups:groups)
        var existing = [UUID:DailyRecord]()
        for row in rows {
            guard let id = row.logSyncID, let group = VaultLogGroup.group(for:row.category),
                  existing[id] == nil else {
                throw VaultProblem("Missing or duplicate daily log ID. Check local entries.")
            }
            existing[id] = row
            if snapshot.removed?.contains(group.keyPrefix + id.uuidString) == true { context.delete(row) }
        }
        for entry in snapshot.logs ?? [] where entry.included(in: groups) {
            guard unchanged[entry.key] != .log(entry) else { continue }
            let row = existing[entry.id] ?? DailyRecord(entry.category,entry.note,entry.amount)
            guard VaultLogGroup.group(for:row.category) == entry.group else {
                throw VaultProblem("Unexpected log category change. No local changes saved.")
            }
            row.logSyncID = entry.id
            row.category = entry.category
            row.note = entry.note
            row.amount = entry.amount
            row.created = entry.created
            if existing[entry.id] == nil { context.insert(row) }
        }
    }
}
