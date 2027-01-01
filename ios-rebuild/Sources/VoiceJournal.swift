import Foundation

enum VoiceJournal {
    static func parse(_ input: String) -> SpokenAction? {
        let text = input.lowercased()
        let patterns: [(String,String)] = [
            (#"^(?:i )?(?:drank|log|record) (\d+) (?:oz|ounces?)(?: of)? water$"#,"Water (oz)"),
            (#"^(?:log|record) (\d+) (?:g|grams?)(?: of)? protein$"#,"Protein (g)"),
            (#"^(?:log|record) (\d+) minutes?(?: of)? (?:training|exercise|workout)$"#,"Training (min)"),
            (#"^(?:i )?(?:spent|log expense|record expense) \$?(\d+(?:\.\d{1,2})?)(?: dollars?)?(?: (?:on |for )?(.+))?$"#,"Expense"),
            (#"^(?:i )?(?:earned|log income|record income) \$?(\d+(?:\.\d{1,2})?)(?: dollars?)?(?: (?:from )?(.+))?$"#,"Income")
        ]
        for (pattern,label) in patterns {
            guard let re = try? NSRegularExpression(pattern:pattern,options:.caseInsensitive),
                  let hit = re.firstMatch(in:input,range:NSRange(input.startIndex...,in:input)),
                  let range = Range(hit.range(at:1),in:input) else { continue }
            let money = label == "Expense" || label == "Income"
            let raw = String(input[range])
            guard let amount = money ? BudgetMonth.limitCents(raw) : Int(raw),
                  amount > 0, amount <= (money ? 1_000_000_000 : 100_000) else {
                return .clarify("Check the amount and try again.")
            }
            var note = ""
            if hit.numberOfRanges > 2, let title = Range(hit.range(at:2),in:input) { note = String(input[title]) }
            return .record(label,amount,note)
        }
        if ["log expense","log income","i spent ","spent ","i earned ","record expense"].contains(where:text.hasPrefix) {
            return .clarify("Use a dollar amount and a description, like “I spent 12.50 on lunch.”")
        }
        return nil
    }
}

// Parse only the owner's words. A recognized but invalid sequence returns []
// so no fragment of a failed command is ever executed or sent to a provider.
extension VoiceJournal {
    static func batch(_ raw: String, now: Date = Date(), calendar: Calendar = .current) -> [SpokenAction]? {
        let input = SpokenAction.normalized(raw)
        let prefix = input.range(of: #"(?i)^(?:run(?: these)? actions|do these actions|run a sequence)\b[:, ]*"#, options: .regularExpression)
        let text = prefix.map { String(input[$0.upperBound...]) } ?? input
        if prefix == nil && text.range(of: #"(?i)\bthen\b"#, options: .regularExpression) == nil { return nil }
        guard text.utf16.count <= 3200, !text.contains(where: \.isNewline), !text.contains("://") else { return [] }
        let parts = text.replacingOccurrences(of: #"(?i)\s*,?\s+\b(?:and )?then\b\s+|\s*;\s*"#,
                                              with: "\n", options: .regularExpression)
            .components(separatedBy: "\n").map { SpokenAction.normalized($0) }
        func parseStep(_ line: String) -> SpokenAction? {
            let action = parse(line) ?? SpokenAction.parse(line, now: now, calendar: calendar)
            if case .task(let name, let due)? = action, due == now {
                return .task(name, now.addingTimeInterval(3600))
            }
            return action
        }
        if prefix == nil, let first = parts.first, parseStep(first) == nil { return nil }
        guard (2...20).contains(parts.count), parts.allSatisfy({ (1...150).contains($0.count) }) else { return [] }
        var actions: [SpokenAction] = []
        var recentTask: String?
        for part in parts {
            var resolved = part
            let command = part.lowercased()
            if let recentTask, ["prioritize it", "prioritise it", "prioritize that task"].contains(command) {
                resolved = "prioritize task " + recentTask
            } else if let recentTask, command.hasPrefix("rename it to ") {
                resolved = "rename task " + recentTask + " to " + String(part.dropFirst("rename it to ".count))
            } else if let recentTask, command.hasPrefix("link it to goal ") {
                resolved = "link task " + recentTask + " to goal " + String(part.dropFirst("link it to goal ".count))
            } else if let recentTask, command.hasPrefix("make it depend on ") {
                resolved = "make task " + recentTask + " depend on " + String(part.dropFirst("make it depend on ".count))
            } else if let recentTask, command.hasPrefix("move it to ") {
                resolved = "move task " + recentTask + " to " + part.dropFirst("move it to ".count)
            }
            guard let action = parseStep(resolved), !actions.contains(action) else { return [] }
            switch action {
            case .event, .reminder, .clarify: return []
            case .task(let name, _), .prioritize(let name), .move(let name, _): recentTask = name
            case .rename(_,let name), .linkGoal(let name,_), .prerequisite(let name,_), .setPriority(let name,_): recentTask = name
            case .record, .checkIn, .finish, .finishGoal, .newHabit, .newGoal, .draft, .journal: recentTask = nil
            }
            actions.append(action)
        }
        return actions
    }
}
