import Foundation
import SwiftData

extension FridayRegistry {
    @MainActor static func propose(_ area:Area,text:String,db:ModelContext,actions:FridayActions) throws -> String {
        let container = db.container
        if area == .memory {
            let title = String(text.prefix(48))
            return actions.proposeRegistry("Save this memory on this device? It may sync with your vault. “\(text)”") {
                let context = ModelContext(container)
                context.autosaveEnabled = false
                let notes = try context.fetch(FetchDescriptor<CompassMemory>(predicate:#Predicate { $0.content == text }))
                guard notes.isEmpty else { return "This exact memory is already saved." }
                let note = CompassMemory(title:title,content:text)
                let id = note.id
                context.insert(note)
                try context.save()
                let verify = ModelContext(container)
                let query = FetchDescriptor<CompassMemory>(predicate:#Predicate { $0.id == id })
                guard try verify.fetch(query).first?.content == text else { return "Save returned, but the memory could not be verified. Check Memory before retrying." }
                return "Saved in Memory • " + title
            }
        }
        let category: String
        let amount: Int
        let content: String
        switch area {
        case .research: category = "Knowledge"; amount = 0; content = text
        case .health: category = "Health notes"; amount = 0; content = text
        case .documents: category = "Indexed document"; amount = 0; content = text
        case .studio: category = "Draft"; amount = 0; content = text
        case .workouts:
            guard let minutes = workoutMinutes(text) else { return "Use a whole number of minutes. Try “Record workout 30 minutes”." }
            amount = minutes; category = "Training (min)"; content = ""
        default: return "This type of entry must be created on its own page."
        }
        let summary = amount > 0 ? "\(amount) minutes of training today" : category + " • " + content
        let key = "friday-entry:" + UUID().uuidString
        let requested = Date()
        return actions.proposeRegistry("Save in Compass? This record may enter sync or backups. " + summary) {
            guard Calendar.current.isDateInToday(requested) else { return "The day changed. Ask again." }
            let context = ModelContext(container)
            context.autosaveEnabled = false
            let cutoff = Date().addingTimeInterval(-120)
            let duplicate = FetchDescriptor<DailyRecord>(predicate:#Predicate {
                $0.category == category && $0.note == content && $0.amount == amount && $0.created > cutoff
            })
            guard try context.fetchCount(duplicate) == 0 else { return "An identical entry was recently saved. No second copy created." }
            let row = DailyRecord(category,content,amount)
            row.sourceID = key
            context.insert(row)
            try context.save()
            let verify = ModelContext(container)
            let query = FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.sourceID == key })
            guard let saved = try verify.fetch(query).first, saved.category == category, saved.note == content, saved.amount == amount else {
                return "Could not verify the saved record. Check Daily log before repeating the request."
            }
            return "Saved • " + summary
        }
    }
}
