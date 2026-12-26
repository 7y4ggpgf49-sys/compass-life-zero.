import Foundation
import SwiftData

@Model
final class CompassTask {
    var id: UUID
    var title: String
    var dueDate: Date
    var isComplete: Bool
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(), title: String, dueDate: Date = .now, isComplete: Bool = false, createdAt: Date = .now, updatedAt: Date = .now) {
        self.id = id
        self.title = title
        self.dueDate = dueDate
        self.isComplete = isComplete
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

@Model
final class CompassGoal {
    var id: UUID
    var title: String
    var detail: String
    var createdAt: Date
    var updatedAt: Date
    var isComplete: Bool

    init(id: UUID = UUID(), title: String, detail: String = "", isComplete: Bool = false, createdAt: Date = .now, updatedAt: Date = .now) {
        self.id = id
        self.title = title
        self.detail = detail
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.isComplete = isComplete
    }
}

@Model
final class CompassMemory {
    var id: UUID
    var title: String
    var content: String
    var createdAt: Date
    var updatedAt: Date

    init(id: UUID = UUID(), title: String, content: String, createdAt: Date = .now, updatedAt: Date = .now) {
        self.id = id
        self.title = title
        self.content = content
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
