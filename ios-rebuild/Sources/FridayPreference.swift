import Foundation
import SwiftData

@MainActor struct FridayPreference {
    let title: String
    let value: String
    let existingID: UUID?
    let revision: Date?
    let expires = Date().addingTimeInterval(90)

    static func prepare(_ input: String, in db: ModelContext) throws -> Self? {
        guard let change = MemoryRelevance.preference(input) else { return nil }
        guard !change.title.isEmpty else { throw TaskProgress.Problem("Try remember my breakfast is oatmeal, or correct memory: breakfast = oatmeal.") }
        let notes = try db.fetch(FetchDescriptor<CompassMemory>())
        var matches = notes.filter { $0.title.localizedCaseInsensitiveCompare(change.title) == .orderedSame }
        if matches.isEmpty && change.correcting {
            matches = notes.filter { $0.title.localizedCaseInsensitiveCompare("Preference: " + change.title) == .orderedSame }
        }
        guard matches.count <= 1, !change.correcting || !matches.isEmpty else { throw TaskProgress.Problem("Find one matching title in Memory first.") }
        let note = matches.first
        guard note.map({ MemoryPolicy.permitted($0.id) }) ?? true else { throw TaskProgress.Problem("Review this protected memory directly in Memory.") }
        return Self(title: note?.title ?? change.title, value: change.value, existingID: note?.id, revision: note?.updatedAt)
    }

    func apply(in db: ModelContext) throws -> String {
        db.autosaveEnabled = false
        let notes = try db.fetch(FetchDescriptor<CompassMemory>()).filter { $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame }
        guard expires > Date(), notes.count <= 1, notes.first?.id == existingID, notes.first?.updatedAt == revision,
              notes.first.map({ MemoryPolicy.permitted($0.id) }) ?? true else {
            throw TaskProgress.Problem("Memory changed or confirmation expired. Ask again.")
        }
        if let note = notes.first {
            if UserDefaults.standard.bool(forKey:"friday.revisions") { db.insert(DailyRecord("Memory revision", note.title + "\n" + note.content, 0)) }
            try VaultDisk.invalidateGrants([note.id])
            note.content = value
            note.updatedAt = Date()
        } else {
            db.insert(CompassMemory(title: title, content: value))
        }
        try db.save()
        let verify = ModelContext(db.container)
        let key = title
        let current = try verify.fetch(FetchDescriptor<CompassMemory>(predicate:#Predicate { $0.title == key }))
        guard current.count == 1,current.first?.content == value else { throw TaskProgress.Problem("Could not verify the saved memory. Check Memory before retrying.") }
        return "Saved \(title) in Memory."
    }
}
