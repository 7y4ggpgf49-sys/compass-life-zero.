import Foundation
import SwiftData

@Model
final class CompassTask {
    var title: String
    var dueDate: Date
    var isComplete: Bool
    var createdAt: Date

    init(title: String, dueDate: Date = .now, isComplete: Bool = false) {
        self.title = title
        self.dueDate = dueDate
        self.isComplete = isComplete
        self.createdAt = .now
    }
}

@Model
final class CompassGoal {
    var title: String
    var detail: String
    var createdAt: Date
    var isComplete: Bool

    init(title: String, detail: String = "", isComplete: Bool = false) {
        self.title = title
        self.detail = detail
        self.createdAt = .now
        self.isComplete = isComplete
    }
}
