import Foundation

enum FridayAlertCommand: Equatable {
    enum Frequency: String { case once, daily, weekly }
    case timer(Int, pomodoro: Bool)
    case reminder(String, Date, Frequency)
    case clarify(String)

    static func parse(_ raw: String, now: Date = .now, calendar: Calendar = .current) -> Self? {
        let text = SpokenAction.normalized(raw)
            .replacingOccurrences(of:#"(?i)\btwenty[ -]five(?=[ -]minutes?\b)"#,with:"25",options:.regularExpression)
        let timerPrefix = #"(?i)^(?:set|start|begin|run|create)\s+(?:me\s+)?(?:a\s+|an\s+)?(?:\w+[ -](?:minutes?|hours?)[ -])?(?:(?:focus|pomodoro)\s+)?(?:timer|focus session|pomodoro)\b"#
        if text.range(of:timerPrefix,options:.regularExpression) != nil {
            return parseTimer(text)
        }
        let local = #"(?i)^(?:(?:add|create|make|set)(?: me)? (?:a )?)?(?:(?:daily|weekly) )?(?:local|compass) (?:reminder|alert)\b|^(?:remind me (?:locally|in compass)|notify me)\b"#
        let repeating = #"(?i)\b(?:daily|weekly|every (?:day|week|monday|tuesday|wednesday|thursday|friday|saturday|sunday))\b"#
        let repeatRequest = text.range(of:repeating,options:.regularExpression) != nil
        let generic = #"(?i)^(?:remind me|(?:add|create|set)(?: me)? (?:a )?(?:(?:daily|weekly) )?reminder)\b"#
        let matched = text.range(of:local,options:.regularExpression) ?? (repeatRequest ? text.range(of:generic,options:.regularExpression) : nil)
        guard let prefix = matched else { return nil }
        let help = Self.clarify("Try “Set a local reminder to stretch at 4 PM” or “Remind me to stretch every Monday at 4 PM.”")
        guard text.count <= 350, !text.contains(";"), !text.contains(where:\.isNewline) else { return help }
        var body = String(text[prefix.upperBound...])
        let occurrences = text.matchesForAlert(repeating)
        guard occurrences.count <= 1 else { return help }
        var cadence = Frequency.once
        if let rule = occurrences.first {
            let lower = rule.lowercased()
            cadence = ["daily","every day"].contains(lower) ? .daily : .weekly
            let replacement = lower.hasPrefix("every ") && !["every day","every week"].contains(lower) ? String(rule.dropFirst(6)) : ""
            body = body.replacingOccurrences(of:rule,with:replacement,options:.caseInsensitive)
        }
        body = body.replacingOccurrences(of:#"\s+"#,with:" ",options:.regularExpression)
            .trimmingCharacters(in:CharacterSet.whitespaces.union(CharacterSet(charactersIn:",:")))
        guard body.range(of:#"(?i)\b(?:then|except|monthly|weekdays|weekends|every|and remind)\b"#,options:.regularExpression) == nil,
              case let .reminder(title,date)? = SpokenAction.parse("Remind me " + body, now:now, calendar:calendar),
              date > now, !title.isEmpty, title.count <= 120 else { return help }
        return .reminder(title,date,cadence)
    }

    private static func parseTimer(_ text: String) -> Self {
        let help = Self.clarify("Try “Start a 15 minute timer” or “Start a Pomodoro”. Use 1 to 180 whole minutes.")
        guard text.count <= 100 else { return help }
        let lower = text.lowercased()
        let pomodoro = lower.contains("pomodoro")
        let detail = lower.replacingOccurrences(of:#"^(?:set|start|begin|run|create)\s+(?:me\s+)?(?:a\s+|an\s+)?"#,with:"",options:.regularExpression)
            .replacingOccurrences(of:#"\b(?:(?:focus|pomodoro)\s+)?(?:timer|focus session|pomodoro)\b(?:\s+for\b)?"#,with:"",options:.regularExpression)
            .trimmingCharacters(in:.whitespaces)
        if detail.isEmpty && pomodoro { return .timer(25,pomodoro:true) }
        let parts = detail.split { $0 == " " || $0 == "-" }.map(String.init)
        let numbers = ["a":1,"an":1,"one":1,"two":2,"three":3,"four":4,"five":5,"ten":10,"fifteen":15,"twenty":20,"thirty":30,"forty":40,"sixty":60]
        guard parts.count == 2, !detail.hasPrefix("-"), let value = Int(parts[0]) ?? numbers[parts[0]], (1...180).contains(value),
              ["minute","minutes","hour","hours"].contains(parts[1]) else { return help }
        let minutes = value * (parts[1].hasPrefix("hour") ? 60 : 1)
        guard minutes <= 180 else { return help }
        return .timer(minutes,pomodoro:pomodoro)
    }

    var preview: String {
        switch self {
        case .timer(let minutes, let pomodoro):
            if pomodoro { return "Start four \(minutes)-minute Pomodoro rounds with five-minute breaks? Say confirm or cancel." }
            return "Start a \(minutes)-minute focus timer on this iPhone? Say confirm or cancel."
        case .reminder(let title,let date,let frequency):
            return "Schedule a Compass reminder “\(title)” \(frequency.rawValue), starting \(date.formatted())? Notification previews may show details. Say confirm or cancel."
        case .clarify(let message): return message
        }
    }
}

private extension String {
    func matchesForAlert(_ pattern: String) -> [String] {
        guard let expression = try? NSRegularExpression(pattern:pattern) else { return [] }
        return expression.matches(in:self, range:NSRange(startIndex...,in:self)).compactMap { hit in
            Range(hit.range,in:self).map { String(self[$0]) }
        }
    }
}
