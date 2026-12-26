import Foundation
import SwiftData

@Model
final class CompassEntry {
    var id: UUID
    var moduleID: String
    var title: String
    var details: String
    var createdAt: Date
    var updatedAt: Date
    var isComplete: Bool
    var amount: Double?
    var category: String

    init(
        moduleID: String,
        title: String,
        details: String = "",
        category: String = "General",
        amount: Double? = nil
    ) {
        self.id = UUID()
        self.moduleID = moduleID
        self.title = title
        self.details = details
        self.createdAt = .now
        self.updatedAt = .now
        self.isComplete = false
        self.amount = amount
        self.category = category
    }
}

enum CompassLocalCapabilities {
    static let offlineModules: Set<String> = [
        "ai", "planning", "money", "health", "studio", "system",
        "chat", "agents", "tools", "memory", "research", "voice",
        "automation", "communications", "cloud", "security"
    ]

    static let networkModules: Set<String> = ["ai", "voice", "cloud"]

    static func supportsLocalRecords(_ moduleID: String) -> Bool {
        offlineModules.contains(moduleID)
    }

    static func requiresNetworkForFullFunction(_ moduleID: String) -> Bool {
        networkModules.contains(moduleID)
    }
}


enum CompassDeletionService {
    static func delete(_ entries: [CompassEntry], from context: ModelContext) throws {
        var seen = Set<UUID>()
        let unique = entries.filter { seen.insert($0.id).inserted }
        guard !unique.isEmpty else { return }
        try context.transaction {
            for entry in unique {
                context.delete(entry)
            }
        }
    }
}
