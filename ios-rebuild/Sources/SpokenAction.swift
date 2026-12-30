import Foundation

// Only parse the user's input. Provider output never enters the action dispatcher.
enum SpokenAction: Equatable {
    case task(String, Date)
    case finish(String)
    case checkIn(String)
    case prioritize(String)
    case finishGoal(String)
    case record(String,Int,String)
    case move(String,Date)
    case reminder(String, Date)
    case event(String, Date, Int)
    case rename(String,String)
    case setPriority(String,Int)
    case newGoal(String)
    case linkGoal(String,String)
    case prerequisite(String,String)
    case newHabit(String)
    case draft(String)
    case journal(String)
    case clarify(String)

    static func normalized(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: #"(?i)^(?:hey[ ,]+)?friday[ ,.!:]+|[.?!]+$"#, with:"", options:.regularExpression)
            .replacingOccurrences(of: #"(?i)^(?:(?:can|could|would|will) you |please )+(?:please )?"#,with:"",options:.regularExpression)
            .trimmingCharacters(in:.whitespaces)
    }

    static func parse(_ input: String, now: Date = .now, calendar: Calendar = .current) -> Self? {
        let text = normalized(input)
        guard text.count < 4096 else { return nil }
        func match(_ pattern: String, _ s: String) -> Range<String.Index>? {
            s.range(of: pattern, options:[.regularExpression,.caseInsensitive])
        }
        let trim = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn:",:"))
        let edits: [(String, String, (String,String) -> SpokenAction)] = [
            ("rename task ", " to ", Self.rename),
            ("link task ", " to goal ", Self.linkGoal),
            ("assign task ", " to goal ", Self.linkGoal),
            ("make task ", " depend on ", Self.prerequisite)
        ]
        let lower = text.lowercased()
        for (prefix,separator,build) in edits where lower.hasPrefix(prefix) {
            let payload = text.dropFirst(prefix.count)
            guard let split = payload.range(of:separator,options:.caseInsensitive) else { return .clarify("Use an exact task name and a destination.") }
            let name = payload[..<split.lowerBound].trimmingCharacters(in:trim)
            var value = payload[split.upperBound...].trimmingCharacters(in:trim)
            if prefix == "make task ", value.lowercased().hasPrefix("task ") { value = String(value.dropFirst(5)) }
            guard (1...120).contains(name.count), (1...120).contains(value.count),
                  !value.contains("://"), !text.contains(where:\.isNewline) else { return .clarify("Use short, single-line names.") }
            return build(name,value)
        }
        let additions: [(String,(String) -> SpokenAction)] = [
            ("create goal ", Self.newGoal), ("add goal ", Self.newGoal),
            ("create habit ", Self.newHabit), ("add habit ", Self.newHabit),
            ("save draft ", Self.draft), ("save studio draft ", Self.draft),
            ("journal ", Self.journal), ("add journal entry ", Self.journal),
            ("lower priority of task ", { .setPriority($0,0) }),
            ("reset priority of task ", { .setPriority($0,1) })
        ]
        for (prefix,build) in additions where lower.hasPrefix(prefix) {
            let title = text.dropFirst(prefix.count).trimmingCharacters(in:trim)
            guard !title.isEmpty, title.count <= (prefix.contains("draft") || prefix.contains("journal") ? 1200 : 120) else {
                return .clarify("Use a shorter, nonempty title or entry.")
            }
            return build(title)
        }
        if lower.hasPrefix("follow up with ") {
            let body = String(text.dropFirst("follow up with ".count))
            guard case let .reminder(name,due)? = parse("Remind me to contact " + body,now:now,calendar:calendar), name.hasPrefix("contact ") else {
                return .clarify("Try follow up with Alex tomorrow at 3 PM.")
            }
            return .task("Awaiting reply • " + String(name.dropFirst("contact ".count)),due)
        }
        let changes: [(String, (String) -> SpokenAction)] = [
            (#"^(?:check in for|log|complete) (?:my )?habit "#, Self.checkIn),
            (#"^(?:prioritize|prioritise) (?:my |the )?task "#, Self.prioritize),
            (#"^(?:finish|complete) (?:my )?goal "#, Self.finishGoal)
        ]
        for (pattern,action) in changes {
            if let prefix = match(pattern,text) {
                let name = String(text[prefix.upperBound...]).trimmingCharacters(in:trim)
                guard !name.isEmpty else { return .clarify("Which one? Include its exact name.") }
                return action(name)
            }
        }
        if let start = match(#"^(?:move|reschedule|postpone) (?:my |the )?task "#, text) {
            let rest = String(text[start.upperBound...])
            guard let split = rest.range(of:" to ",options:[.caseInsensitive,.backwards]),
                  case let .reminder("reschedule",date)? = parse("Remind me to reschedule " + String(rest[split.upperBound...]),now:now,calendar:calendar) else {
                return .clarify("Try move task buy milk to tomorrow at 5 PM.")
            }
            return .move(String(rest[..<split.lowerBound]),date)
        }
        if let start = match(#"^(?:mark |complete |finish |check off )(?:(?:the |my )?task )?"#, text) {
            var item = String(text[start.upperBound...])
            if let suffix = match(#" (?:as )?(?:complete|completed|done|finished)$"#,item) {
                item.removeSubrange(suffix)
            } else if text.lowercased().hasPrefix("mark ") { return nil }
            return .finish(item.trimmingCharacters(in:trim))
        }
        if match(#"^(?:what|show|tell|list|read|when)"#,text) != nil { return nil }
        let prefixes = [
            #"^(?:add|create|make|set|start) (?:me )?(?:a |an |new |a new )?(?:task|to-do|todo)\b[: ,]*(?:called |named |to )?"#,
            #"^(?:remind me\b|(?:set|add|create) (?:me )?(?:a )?reminder\b)[: ,]*(?:to )?"#,
            #"^(?:schedule\b|(?:add|create|book) (?:a |an )?(?:calendar )?event\b)[: ,]*(?:called |named )?"#
        ]
        guard let kind = prefixes.indices.first(where:{ match(prefixes[$0],text) != nil }),
              let prefix = match(prefixes[kind],text) else { return nil }
        var body = String(text[prefix.upperBound...]).trimmingCharacters(in:trim)
        let help = Self.clarify("I need one title and a clear time. Try “Remind me to call Alex tomorrow at 3 PM.”")
        if body.contains(";") && kind == 0 { return nil }
        if match(#"\b(?:every|recurring|daily|weekly|monthly|except|next week)\b"#,body) != nil {
            return .clarify("For repeating requests use Progress or Routines. I didn’t schedule anything.")
        }
        var duration = 30
        if kind == 2, let length = match(#" for \d+ (?:minutes?|hours?)$"#,body) {
            let words = body[length].split(separator:" ")
            guard words.count == 3,let unit = words.last,let n = Int(words[1]), (1...1440).contains(n) else { return help }
            duration = n * (unit.lowercased().hasPrefix("hour") ? 60 : 1)
            guard duration <= 1440 else { return help }
            body.removeSubrange(length)
        }
        var date: Date?
        var explicitClock = false
        if let relative = match(#"\bin (?:\d+|an?|one|two|five|ten|fifteen|twenty|thirty) (?:minutes?|hours?)\b"#,body) {
            let parts = body[relative].lowercased().split(separator:" ").map(String.init)
            let numbers = ["a":1,"an":1,"one":1,"two":2,"five":5,"ten":10,"fifteen":15,"twenty":20,"thirty":30]
            guard parts.count == 3,let n = Int(parts[1]) ?? numbers[parts[1]], (1...10080).contains(n) else { return help }
            date = calendar.date(byAdding:parts[2].hasPrefix("hour") ? .hour : .minute,value:n,to:now)
            body.removeSubrange(relative)
            explicitClock = true
        } else {
            let day = match(#"\b(?:(?:for|on) )?(?:today|tomorrow|monday|tuesday|wednesday|thursday|friday|saturday|sunday)\b"#,body)
            var base = now
            if let day {
                guard let weekday = body[day].lowercased().split(separator:" ").last else { return help }
                let name = String(weekday)
                let weekdays = ["sunday","monday","tuesday","wednesday","thursday","friday","saturday"]
                var offset = name == "tomorrow" ? 1 : 0
                if let number = weekdays.firstIndex(of:name) {
                    offset = (number + 1 - calendar.component(.weekday,from:now) + 7) % 7
                    if offset == 0 { offset = 7 }
                }
                guard let value = calendar.date(byAdding:.day,value:offset,to:now) else { return help }
                base = value
                body.removeSubrange(day)
            }
            if let clock = match(#"\b(?:at |by |for )?(?:noon|\d{1,2}(?::\d{2})?\s*[ap]\.?m\.?|\d{1,2}:\d{2})\b"#,body) {
                let raw = body[clock].lowercased().replacingOccurrences(of:#"^(?:at |by |for )|\s|\."#,with:"",options:.regularExpression)
                let parts = raw.split(whereSeparator:{ !$0.isNumber })
                var hour = raw == "noon" ? 12 : Int(parts.first ?? "") ?? -1
                let minute = parts.count > 1 ? Int(parts[1]) ?? -1 : 0
                if raw.hasSuffix("am") || raw.hasSuffix("pm") {
                    guard (1...12).contains(hour) else { return help }
                    hour = hour % 12 + (raw.hasSuffix("pm") ? 12 : 0)
                }
                guard (0...23).contains(hour), (0...59).contains(minute),
                      var value = calendar.date(bySettingHour:hour,minute:minute,second:0,of:base),
                      calendar.component(.hour,from:value) == hour else { return help }
                if day == nil && value <= now {
                    guard let next = calendar.date(byAdding:.day,value:1,to:value) else { return help }
                    value = next
                }
                date = value
                explicitClock = true
                body.removeSubrange(clock)
            } else if day != nil {
                date = calendar.date(bySettingHour:18,minute:0,second:0,of:base)
            }
        }
        body = body.trimmingCharacters(in:trim)
            .replacingOccurrences(of:#"(?i)^to |\s+for$"#,with:"",options:.regularExpression)
            .replacingOccurrences(of:#"\s+"#,with:" ",options:.regularExpression)
        guard !body.isEmpty, body.count <= 240,
              match(#"\b(?:today|tomorrow|tonight|yesterday|at \d|next (?:mon|tue|wed|thu|fri|sat|sun)|in \d+ (?:minutes?|hours?|days?)|and (?:add|create|schedule|remind))"#,body) == nil else { return help }
        if kind == 0 {
            if let date, date <= now { return .clarify("That time has passed. Give me a future task time.") }
            return .task(body,date ?? now)
        }
        guard explicitClock, let date, date > now else { return help }
        return kind == 1 ? .reminder(body,date) : .event(body,date,duration)
    }
}
