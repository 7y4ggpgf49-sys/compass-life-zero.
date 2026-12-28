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
        guard text.utf16.count <= 900, !text.contains(where: \.isNewline), !text.contains("://") else { return [] }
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
        guard (2...5).contains(parts.count), parts.allSatisfy({ (1...150).contains($0.count) }) else { return [] }
        var actions: [SpokenAction] = []
        for part in parts {
            guard let action = parseStep(part), !actions.contains(action) else { return [] }
            switch action {
            case .event, .reminder, .clarify: return []
            case .record, .task, .checkIn, .prioritize, .move, .finish, .finishGoal: actions.append(action)
            }
        }
        return actions
    }
}
