import Foundation

enum AgendaPeriod: String {
    case today, tomorrow, week

    func interval(now: Date = Date(), calendar: Calendar = .current) -> DateInterval? {
        let midnight = calendar.startOfDay(for: now)
        guard let start = calendar.date(byAdding: .day, value: self == .tomorrow ? 1 : 0, to: midnight),
              let end = calendar.date(byAdding: .day, value: self == .week ? 7 : 1, to: start) else { return nil }
        return DateInterval(start: start, end: end)
    }
}

enum LocalIntent: Equatable {
    case tasks([String],Bool), goal(String), memory(String), today, help, online
    case recall(String)
    case agenda(AgendaPeriod), reminders(AgendaPeriod)

    static func parse(_ input: String) -> LocalIntent {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".?!"))
        if ["my day","today","morning briefing","show my tasks"].contains(lower) { return .today }
        for prefix in ["what do you remember about", "search memory", "recall", "what do you know about"] where lower == prefix || lower.hasPrefix(prefix + " ") {
            return .recall(String(lower.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces))
        }
        let prefixes = ["create tasks for tomorrow","add task for tomorrow","create task for tomorrow","add task","create task","create tasks","new task","add goal","create goal","remember"]
        for prefix in prefixes where lower == prefix || lower.hasPrefix(prefix + " ") || lower.hasPrefix(prefix + ":") {
            let body = String(text.dropFirst(prefix.count)).trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ":")))
            guard !body.isEmpty else { return .help }
            if prefix == "remember" { return .memory(body) }
            if prefix.hasSuffix("goal") { return .goal(body) }
            let items = body.components(separatedBy: ";").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
            guard (1...30).contains(items.count) else { return .help }
            return .tasks(items,prefix.hasSuffix("tomorrow"))
        }
        // Match device queries before any provider sees them, including dictated punctuation.
        let words = lower.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        let terms = Set(words)
        let personal = !terms.isDisjoint(with: ["my","i","me"])
        let period: AgendaPeriod = terms.contains("tomorrow") ? .tomorrow :
            (lower.contains("next 7 days") || lower.contains("next seven days") ? .week : .today)
        let calendarTerms = ["schedule","calendar","agenda","events","appointments","meetings","tasks","plans","day"]
        let explicitDay = !terms.isDisjoint(with: ["tomorrow","today"]) || period == .week
        let read = ["what","whats","when","which","show","list","read","tell","do","am","give","how","any","my","today","tomorrow"].contains(words.first ?? "")
        if terms.contains("reminders") && (personal || explicitDay || words.count == 1) && (read || words.first == "reminders") {
            return .reminders(period)
        }
        if !terms.isDisjoint(with: calendarTerms) && (personal || explicitDay || words.count == 1) &&
            (read || calendarTerms.contains(words.first ?? "")) {
            return .agenda(period)
        }
        if explicitDay && (lower.contains("do i have") || lower.contains("am i doing") || lower.contains("am i busy")) {
            return .agenda(period)
        }
        return .online
    }
}
