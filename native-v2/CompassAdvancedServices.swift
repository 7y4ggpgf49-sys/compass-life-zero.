import Foundation

// Deterministic engines shared by native workspaces. Rules remain testable without network access.

struct CompassPlanningNode: Equatable {
    let id: UUID
    let prerequisiteID: UUID?
    let isComplete: Bool
}

enum CompassPlanningEngine {
    enum ValidationError: Error, Equatable { case missingPrerequisite, selfDependency, dependencyCycle }

    static func validate(nodes: [CompassPlanningNode]) throws {
        let byID = Dictionary(uniqueKeysWithValues: nodes.map { ($0.id, $0) })
        for node in nodes {
            guard let prerequisite = node.prerequisiteID else { continue }
            guard prerequisite != node.id else { throw ValidationError.selfDependency }
            guard byID[prerequisite] != nil else { throw ValidationError.missingPrerequisite }
        }
        var visiting = Set<UUID>(), visited = Set<UUID>()
        func visit(_ id: UUID) throws {
            if visited.contains(id) { return }
            guard visiting.insert(id).inserted else { throw ValidationError.dependencyCycle }
            if let next = byID[id]?.prerequisiteID { try visit(next) }
            visiting.remove(id)
            visited.insert(id)
        }
        for node in nodes { try visit(node.id) }
    }

    static func isBlocked(_ node: CompassPlanningNode, nodes: [CompassPlanningNode]) -> Bool {
        guard let prerequisite = node.prerequisiteID else { return false }
        return nodes.first(where: { $0.id == prerequisite })?.isComplete == false
    }

    static func nextOccurrence(after date: Date, frequency: String, calendar: Calendar = .current) -> Date? {
        let component: Calendar.Component
        switch frequency {
        case "Daily": component = .day
        case "Weekly": component = .weekOfYear
        case "Monthly": component = .month
        case "Yearly": component = .year
        default: return nil
        }
        return calendar.date(byAdding: component, value: 1, to: date)
    }

    static func recoverOccurrences(due: Date, frequency: String, through cutoff: Date,
                                   maximum: Int = 100, calendar: Calendar = .current) -> [Date] {
        guard maximum > 0, maximum <= 1000 else { return [] }
        var result: [Date] = [], cursor = due
        while result.count < maximum,
              let next = nextOccurrence(after: cursor, frequency: frequency, calendar: calendar),
              next <= cutoff, next > cursor {
            result.append(next)
            cursor = next
        }
        return result
    }

    static func milestoneState(target: Date, completed: Bool, now: Date = .now) -> String {
        if completed { return "Complete" }
        return Calendar.current.startOfDay(for: target) < Calendar.current.startOfDay(for: now)
            ? "Overdue" : "Upcoming"
    }
    
    static func canVerifyMilestone(isComplete: Bool, requiredTaskComplete: Bool?) -> Bool {
        if isComplete { return true }
        guard let requiredTaskComplete else { return true }
        return requiredTaskComplete
    }
}

struct CompassFinancialTransaction: Equatable {
    let date: Date
    let title: String
    let amount: Decimal
    let account: String
    let externalID: String?
}

enum CompassReconciliationStatus: Equatable { case matched, duplicate, unmatched }

enum CompassFinancialReconciliation {
    static func fingerprint(_ item: CompassFinancialTransaction) -> String {
        let day = Calendar(identifier: .gregorian).startOfDay(for: item.date).timeIntervalSince1970
        let title = item.title.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
        let amount = NSDecimalNumber(decimal: item.amount).stringValue
        let account = item.account.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return [String(Int(day)), title, amount, account].joined(separator: "|")
    }

    static func classify(_ imported: [CompassFinancialTransaction],
                         existing: [CompassFinancialTransaction]) -> [CompassReconciliationStatus] {
        var known = Set(existing.map(fingerprint))
        return imported.map { item in
            if let id = item.externalID, existing.contains(where: { $0.externalID == id }) { return .matched }
            let key = fingerprint(item)
            if !known.insert(key).inserted { return .duplicate }
            return .unmatched
        }
    }

    static func projectedMonthEnd(spent: Decimal, elapsedDays: Int, totalDays: Int) -> Decimal? {
        guard elapsedDays > 0, totalDays >= elapsedDays, totalDays <= 366, spent >= 0 else { return nil }
        return spent * Decimal(totalDays) / Decimal(elapsedDays)
    }

    static func budgetVariance(target: Decimal, actual: Decimal) -> Decimal? {
        guard target >= 0, actual >= 0 else { return nil }
        return target - actual
    }
}

struct CompassHealthMetricPoint: Equatable {
    let date: Date
    let value: Double?
}

struct CompassHealthGoalSummary: Equatable {
    let average: Double?
    let best: Double?
    let daysMeetingTarget: Int
    let recordedDays: Int
    let completionRate: Double?
}

enum CompassHealthAnalytics {
    static func summarize(_ points: [CompassHealthMetricPoint], target: Double) -> CompassHealthGoalSummary {
        let values = points.compactMap(\.value).filter { $0.isFinite && $0 >= 0 }
        guard !values.isEmpty, target.isFinite, target > 0 else {
            return CompassHealthGoalSummary(average: nil, best: nil, daysMeetingTarget: 0,
                                            recordedDays: values.count, completionRate: nil)
        }
        let met = values.filter { $0 >= target }.count
        return CompassHealthGoalSummary(average: values.reduce(0, +) / Double(values.count),
                                        best: values.max(), daysMeetingTarget: met,
                                        recordedDays: values.count, completionRate: Double(met) / Double(values.count))
    }
}

struct CompassQueuedOperation: Codable, Equatable, Identifiable {
    let id: UUID
    let resourceKey: String
    let payload: Data
    let createdAt: Date
    var attempts: Int
    var nextAttemptAt: Date
    var lastError: String?

    init(id: UUID = UUID(), resourceKey: String, payload: Data, createdAt: Date = .now,
         attempts: Int = 0, nextAttemptAt: Date = .now, lastError: String? = nil) {
        self.id = id
        self.resourceKey = resourceKey
        self.payload = payload
        self.createdAt = createdAt
        self.attempts = max(0, attempts)
        self.nextAttemptAt = nextAttemptAt
        self.lastError = lastError.map { String($0.prefix(300)) }
    }
}

enum CompassOfflineQueuePolicy {
    static func retryDelay(attempt: Int, base: TimeInterval = 5, maximum: TimeInterval = 3600) -> TimeInterval {
        guard attempt > 0 else { return 0 }
        return min(maximum, max(1, base) * pow(2, Double(min(attempt - 1, 20))))
    }

    static func due(_ operations: [CompassQueuedOperation], at date: Date = .now, limit: Int = 25) -> [CompassQueuedOperation] {
        guard limit > 0 else { return [] }
        return operations.filter { $0.nextAttemptAt <= date }
            .sorted { $0.createdAt < $1.createdAt }.prefix(min(limit, 100)).map { $0 }
    }

    static func scheduleRetry(_ operation: CompassQueuedOperation, error: String,
                              at date: Date = .now) -> CompassQueuedOperation {
        var updated = operation
        updated.attempts = min(operation.attempts + 1, 30)
        updated.nextAttemptAt = date.addingTimeInterval(retryDelay(attempt: updated.attempts))
        updated.lastError = String(error.prefix(300))
        return updated
    }
}

enum CompassSyncConflictResolver {
    enum Resolution: Equatable { case keepLocal, useRemote, needsUserReview }
    static func resolve(localUpdated: Date, remoteUpdated: Date, localHasUnsyncedChanges: Bool) -> Resolution {
        if localHasUnsyncedChanges && remoteUpdated != localUpdated { return .needsUserReview }
        return remoteUpdated > localUpdated ? .useRemote : .keepLocal
    }
}

struct CompassCalendarConflict: Equatable {
    let eventID: String
    let start: Date
    let end: Date
}

enum CompassCalendarConflictDetector {
    static func overlaps(start: Date, end: Date, existing: [CompassCalendarConflict],
                         excluding eventID: String? = nil) -> [CompassCalendarConflict] {
        guard end > start else { return [] }
        return existing.filter { event in
            event.eventID != eventID && event.end > event.start &&
            start < event.end && end > event.start
        }.sorted { $0.start < $1.start }
    }
}
