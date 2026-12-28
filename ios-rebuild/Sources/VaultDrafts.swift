import Foundation
import SwiftData

struct NativeDraftRecord: Codable, Equatable {
    let id: UUID
    let created: Date
    let text: String
    let tags: [String]?

    func validate() throws {
        guard text.utf8.count <= 500_000, (tags?.count ?? 0) <= 20,
              !(tags ?? []).contains(where: { $0.count > 48 }) else {
            throw VaultProblem("A Studio draft exceeds the text or tag limit. No automatic overwrite performed.")
        }
    }
}

@MainActor
enum VaultDrafts {
    static func local(_ context: ModelContext, allocate: Bool) throws -> [NativeDraftRecord] {
        let rows = try context.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Draft" }))
        var assigned = false
        var result: [NativeDraftRecord] = []
        for row in rows {
            if row.draftSyncID == nil && allocate {
                row.draftSyncID = UUID()
                assigned = true
            }
            guard let id = row.draftSyncID else {
                throw VaultProblem("A draft was added during sync. Review again.")
            }
            result.append(NativeDraftRecord(id:id,created:row.created,text:row.note,tags:row.documentTags))
        }
        if assigned { try context.save() }
        return result
    }

    static func apply(_ snapshot: NativeVaultSnapshot, context: ModelContext,
                      unchanged: [String:VaultItem]) throws {
        let rows = try context.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Draft" }))
        var existing = [UUID:DailyRecord]()
        for row in rows {
            guard let id = row.draftSyncID, existing[id] == nil else {
                throw VaultProblem("Missing or duplicate Studio ID. Check local drafts.")
            }
            existing[id] = row
            if snapshot.removed?.contains("draft:" + id.uuidString) == true { context.delete(row) }
        }
        for item in snapshot.drafts ?? [] {
            let version = VaultItem.draft(item)
            guard unchanged[version.key] != version else { continue }
            let row = existing[item.id] ?? DailyRecord("Draft",item.text,0)
            row.draftSyncID = item.id
            row.created = item.created
            row.note = item.text
            row.documentTags = item.tags
            if existing[item.id] == nil { context.insert(row) }
        }
    }
}
