import Foundation

/// The narrow independent path accepts deterministic, direct user commands
/// only. Never run arbitrary model, document, alias or shortcut output here.
struct FridayAuthority {
    var enabled = false
    var edits = false
    var projects = false
    var drafts = false
    var limit = 6

    static var current: Self { read(.standard) }
    static func read(_ defaults:UserDefaults) -> Self {
        return Self(enabled:defaults.bool(forKey:"friday.independent") && !defaults.bool(forKey:"recovery.pause.automation"),
                    edits:defaults.bool(forKey:"friday.independent.edits"),
                    projects:defaults.bool(forKey:"friday.independent.projects"),
                    drafts:defaults.bool(forKey:"friday.independent.drafts"),
                    limit:defaults.object(forKey:"friday.independent.limit") as? Int ?? 6)
    }

    func permits(_ commands: [SpokenAction]) -> Bool {
        guard enabled, (1...20).contains(limit), !commands.isEmpty, commands.count <= limit else { return false }
        return commands.allSatisfy { action in
            switch action {
            case .task: return true
            case .rename, .prioritize, .setPriority, .move: return edits
            case .linkGoal, .prerequisite, .newGoal: return projects
            case .draft: return drafts
            case .finish, .finishGoal, .newHabit, .checkIn, .journal, .record, .reminder, .event, .clarify: return false
            }
        }
    }

    /// Project scaffolding is pure data. Titles never enter the command parser.
    static func project(_ input:String, now:Date = .now) -> [SpokenAction]? {
        let prefixes = ["build project ","start project ","create project "]
        guard let prefix = prefixes.first(where: { input.lowercased().hasPrefix($0) }) else { return nil }
        let text = String(input.dropFirst(prefix.count))
        guard let split = text.range(of:" with ", options:.caseInsensitive), text.count <= 900, !text.contains("://") else { return [] }
        let name = text[..<split.lowerBound].trimmingCharacters(in:.whitespacesAndNewlines)
        let titles = String(text[split.upperBound...])
            .replacingOccurrences(of:#"(?i)\s*,?\s+\b(?:and )?then\b\s+|\s*;\s*"#,with:"\n",options:.regularExpression)
            .components(separatedBy:"\n").map { $0.trimmingCharacters(in:.whitespacesAndNewlines) }
        guard (1...100).contains(name.count), (2...6).contains(titles.count),
              Set(titles.map { $0.lowercased() }).count == titles.count,
              titles.allSatisfy({ (1...100).contains($0.count) }) else { return [] }
        var steps: [SpokenAction] = [.newGoal(name)]
        for (index,title) in titles.enumerated() {
            steps.append(.task(title,now.addingTimeInterval(Double((index + 1) * 1800))))
            steps.append(.linkGoal(title,name))
            if index > 0 { steps.append(.prerequisite(title,titles[index-1])) }
        }
        return steps
    }
}

enum FridayDiagnostics {
    struct Work {
        let id: UUID
        let title: String
        let due: Date
        let minutes: Int
        let requires: [UUID]
    }
    struct Risk: Equatable {
        let reason: String
        let solution: String
    }

    static func risks(_ work: [Work], completed:Set<UUID>, now:Date) -> [Risk] {
        let byID = Dictionary(work.map { ($0.id,$0) },uniquingKeysWith:{ a,_ in a })
        let links = Dictionary(work.map { ($0.id,$0.requires) },uniquingKeysWith:{ a,_ in a })
        var warnings: [Risk] = []
        var cursor = now
        var seen = Set<String>()
        for task in work.sorted(by: { $0.due < $1.due }) {
            let key = task.title.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
            if !seen.insert(key).inserted {
                warnings.append(Risk(reason:"Multiple open tasks named “\(task.title)”",solution:"Check for duplicates before using voice edits."))
            }
            if task.due >= now && task.due <= now.addingTimeInterval(86400) {
                cursor = cursor.addingTimeInterval(Double(max(1,task.minutes)) * 60)
                if cursor > task.due {
                    warnings.append(Risk(reason:"Estimated work exceeds available time before \(task.title)",solution:"Reduce scope or review its deadline. This estimate excludes breaks and meetings."))
                }
            }
            guard !task.requires.isEmpty else { continue }
            guard let ancestors = try? TaskDependencies.ancestors(of:task.id,links:links) else {
                warnings.append(Risk(reason:"Dependency cycle affecting \(task.title)",solution:"Remove the circular prerequisite in Progress."))
                continue
            }
            let open = ancestors.subtracting(completed)
            let blockers = open.compactMap { byID[$0] }
            if blockers.count != open.count {
                warnings.append(Risk(reason:"Missing prerequisite for \(task.title)",solution:"Restore the original task or update the link."))
            }
            if let latest = blockers.max(by:{ $0.due < $1.due }), latest.due >= task.due {
                warnings.append(Risk(reason:"\(latest.title) must precede \(task.title) but is due too late",solution:"Move the prerequisite earlier or extend the dependent deadline."))
            }
        }
        return warnings
    }
}

extension FridayDiagnostics {
    static func budgetRisk(limit:Int, spent:Decimal, remainingBills:Decimal, day:Int, days:Int) -> Risk? {
        guard limit > 0, (1...31).contains(days), day > 0, day <= days, spent >= 0, remainingBills >= 0 else { return nil }
        let budget = Decimal(limit)
        func dollars(_ cents:Decimal) -> String { (cents / 100).formatted(.currency(code:"USD")) }
        if spent > budget { return Risk(reason:"Monthly budget exceeded by " + dollars(spent - budget),solution:"Compare expense records against your budget.") }
        if spent + remainingBills > budget {
            return Risk(reason:"Recorded expenses plus unpaid bills exceed the monthly budget by " + dollars(spent + remainingBills - budget),solution:"Check which bills are already reflected in expenses before adjusting spending.")
        }
        guard day >= 7, day < days else { return nil }
        let estimate = spent * Decimal(days) / Decimal(day)
        guard estimate > budget else { return nil }
        let daily = (budget - spent) / Decimal(days - day)
        return Risk(reason:"At this month’s recorded pace, spending could reach " + dollars(estimate),solution:"The remaining budget averages " + dollars(daily) + " per day. This estimate assumes even spending.")
    }
}
