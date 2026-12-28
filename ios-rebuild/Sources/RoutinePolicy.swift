import Foundation

struct RoutinePolicy: Codable, Equatable {
    var trigger: RoutineEvent?
    var threshold: Int?
    var sequential: Bool?
    var spacing = 15
    var allowedDays = Set(1...7)
    var after: UUID?
    var habit: UUID?
    var goal: UUID?
    var billWindow: Int?
    var eventName = ""
    var waitForPrevious = false
    var highPriority = false
    var previous: [UUID] = []

    static func read(_ bytes: Data?) throws -> Self {
        guard let bytes else { return Self() }
        let rule = try JSONDecoder().decode(Self.self,from:bytes)
        guard (1...100000).contains(rule.threshold ?? 1), !rule.allowedDays.isEmpty, rule.allowedDays.isSubset(of:Set(1...7)),
              (5...180).contains(rule.spacing), rule.previous.count <= 12,
              (0...30).contains(rule.billWindow ?? 0), rule.eventName.count <= 100
        else { throw CocoaError(.fileReadCorruptFile) }
        return rule
    }

    func waiting(now:Date, last: Date?, priorRun:Date?, completed:Set<UUID>,
                 calendar: Calendar = .current) -> String? {
        if !allowedDays.contains(calendar.component(.weekday,from:now)) { return "Waiting for an allowed weekday." }
        if after != nil {
            guard let priorRun, priorRun > (last ?? Date.distantPast), priorRun <= now else {
                return "Waiting for a new run of the prerequisite routine."
            }
        }
        if waitForPrevious && !Set(previous).isSubset(of:completed) {
            return "Previous steps are unfinished or missing."
        }
        return nil
    }
}

enum RoutineEvent: String, Codable, CaseIterable {
    case done = "Completed tasks", expenses = "Expense", income = "Income", water = "Water (oz)"
    case exercise = "Training (min)", work = "Work (min)", study = "Learning (min)"
    case sleep = "Sleep (min)", protein = "Protein (g)", calories = "Calories"
    case journal = "Journal", draft = "Draft", knowledge = "Knowledge", decisions = "Decisions"
    case created = "Tasks created", goals = "Completed goals"

    var countsEntries: Bool {
        switch self {
        case .journal, .draft, .knowledge, .decisions: return true
        default: return false
        }
    }
    var money: Bool { self == .income || self == .expenses }
    func reached(_ amount: Double, threshold: Int) -> Bool {
        amount >= Double(threshold) * (money ? 100 : 1)
    }
}
