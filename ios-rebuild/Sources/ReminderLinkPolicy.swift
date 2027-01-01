import Foundation

/// Completion only. Never guess identity from similar titles, recreate a
/// disappeared item, or send edits to a different account after a list move.
struct ReminderLinkPolicy: Codable, Equatable {
    struct Endpoint: Codable, Equatable {
        let task: UUID
        let reminder, source, list: String
        let taskTitle, reminderTitle: String
        let taskDue: Date
        let reminderDue: DateComponents?
    }
    struct Link: Codable, Identifiable, Equatable {
        var id: UUID { pair.task }
        let pair: Endpoint
        var completed: Bool
        var checked: Date
        var state: State = .matched
        var failures = 0
        var nextAttempt: Date?
        mutating func mark(_ result:State, now:Date) {
            state = result
            if result == .pending {
                failures = min(5, failures+1)
                nextAttempt = now.addingTimeInterval(Double(15 << failures))
            } else {
                failures = 0
                nextAttempt = nil
                if result == .matched { checked = now }
            }
        }
        func ready(_ date:Date, manual:Bool) -> Bool {
            manual || (failures < 5 && (nextAttempt ?? .distantPast) <= date)
        }
    }
    enum State:String, Codable {
        case matched = "Completion matched"
        case pending = "Pending verification"
        case missing = "Record unavailable • no recreation"
        case changed = "Identity or schedule changed • review and relink"
        case reopened = "Reopened • review both records"
        case restricted = "Permission, read-only list or recurrence prevents sync"
        case dependency = "Check task dependencies before completing"
    }
    enum Decision:Equatable {
        case completeTask, completeReminder, matched(Bool), stop(State)
    }
    static func reconcile(_ link:Link, endpoint:Endpoint?, local:Bool, apple:Bool, allowed:Bool) -> Decision {
        guard allowed else { return .stop(.restricted) }
        guard let endpoint else { return .stop(.missing) }
        guard link.pair == endpoint else { return .stop(.changed) }
        if local == apple { return .matched(local) }
        guard !link.completed else { return .stop(.reopened) }
        return apple ? .completeTask : .completeReminder
    }
    private(set) var schema = 1
    var links = [Link]()
    var paused = false
    var valid:Bool {
        schema == 1 && links.count <= 32 &&
        Set(links.map(\.id)).count == links.count &&
        Set(links.map { $0.pair.reminder }).count == links.count &&
        links.allSatisfy { !$0.pair.list.isEmpty && !$0.pair.source.isEmpty && !$0.pair.reminder.isEmpty && (0...5).contains($0.failures) }
    }
    enum LinkError:Error { case duplicateOrInvalid }
    mutating func add(_ endpoint:Endpoint, now:Date) throws {
        var candidate = self
        candidate.links.append(.init(pair:endpoint,completed:false,checked:now))
        guard candidate.valid else { throw LinkError.duplicateOrInvalid }
        self = candidate
    }
}
