import Foundation

enum FridayPlanning {
    static func clip(_ value: String, units: Int) -> String {
        guard units > 0 else { return "" }
        var result = ""
        var remaining = units
        for character in value {
            remaining -= String(character).utf16.count
            if remaining < 0 { break }
            result.append(character)
        }
        return result
    }

    // Only explicit sequence commands can take this path. No model output is parsed.
    static func sequence(_ input: String) -> [String]? {
        let prefixes = ["create a task chain ", "add a task chain ", "queue tasks ", "create linked tasks "]
        guard let prefix = prefixes.first(where: { input.lowercased().hasPrefix($0) }) else { return nil }
        let value = String(input.dropFirst(prefix.count))
        guard value.utf16.count <= 2200 else { return [] }
        let parts = value.replacingOccurrences(of:#"(?i)\s*,?\s+\b(?:and )?then\b\s+|\s*;\s*"#,with:"\n",options:.regularExpression)
            .components(separatedBy:"\n").map { $0.trimmingCharacters(in:.whitespacesAndNewlines) }
        return validatedChain(parts)
    }

    static func validatedChain(_ titles: [String]) -> [String] {
        let parts = titles.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard (2...20).contains(parts.count),
              Set(parts.map { $0.lowercased() }).count == parts.count,
              parts.allSatisfy({ (1...100).contains($0.count) && !$0.contains("://") && !$0.contains(where:\.isNewline) }) else { return [] }
        return parts
    }

    // Share the excerpt budget equally so one long answer cannot displace other roles.
    static func digest(_ reports: [String], units: Int) -> String {
        guard !reports.isEmpty, units > reports.count * 2 else { return "" }
        let budget = (units - 2 * (reports.count - 1)) / reports.count
        return reports.map { clip($0,units:budget) }.joined(separator:"\n\n")
    }
}

enum CompassRequestPolicy {
    static func transient(_ error: NSError) -> Bool {
        if error.domain == "CompassBackend" { return [408,429,500,502,503,504].contains(error.code) }
        return error.domain == NSURLErrorDomain && [URLError.Code.timedOut.rawValue, URLError.Code.networkConnectionLost.rawValue, URLError.Code.cannotConnectToHost.rawValue].contains(error.code)
    }
    static func context(_ rows: [[String:String]], question: String, limit: Int) -> [[String:String]] {
        guard limit >= 4, rows.count > limit else { return Array(rows.suffix(max(0,limit))) }
        func terms(_ text: String) -> Set<String> {
            Set(text.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber })
                .map(String.init).filter { $0.count > 2 })
                .subtracting(["you","the","what","can","was","and","for","how","are","with","did","that","this","about","have","from"])
        }
        let tokens = terms(question)
        var best = 0
        var chosen: Int?
        for i in 0..<(rows.count - limit + 1) where rows[i]["role"] == "user" && rows[i+1]["role"] == "assistant" {
            let q = terms(rows[i]["content"] ?? "")
            let a = terms(rows[i+1]["content"] ?? "")
            let score = tokens.intersection(q).count * 2 + tokens.intersection(a).count
            if score > 0 && score >= best { best = score; chosen = i }
        }
        guard let index = chosen else { return Array(rows.suffix(limit)) }
        return [rows[index],rows[index+1]] + Array(rows.suffix(limit - 2))
    }
    static func requestNeedsServer(_ text: String) -> Bool {
        let lower = text.lowercased()
        return text.count > 1800 || ["latest","news","weather","look up","research","right now","current price","online","search the web","sources","today's score","live data"].contains { lower.contains($0) }
    }
}
enum MemoryRelevance {
    static func tokens(_ text: String) -> Set<String> {
        let ignored: Set<String> = ["the","and","for","with","what","how","you","your","this","that","about","please","would","could"]
        return Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 && !ignored.contains($0) })
    }
    static func score(_ query: Set<String>, _ title: String, _ content: String) -> Int {
        let titleTokens = tokens(title)
        let bodyTokens = tokens(content)
        return query.intersection(titleTokens).count * 3 + query.intersection(bodyTokens).count
    }
}

extension MemoryRelevance {
    static func ranked(_ notes: [(String, String)], for question: String) -> [Int] {
        let query = tokens(question)
        var scores: [(Int, Int)] = []
        for (index, note) in notes.enumerated() {
            let exact = query.intersection(tokens(note.0)).count
            let preference = note.0.lowercased().hasPrefix("preference:")
            let weight = score(query, note.0, note.1) + exact * 3 + (preference && exact > 0 ? 5 : 0)
            if weight > 0 { scores.append((index, weight)) }
        }
        scores.sort { $0.1 == $1.1 ? $0.0 < $1.0 : $0.1 > $1.1 }
        var seen = Set<String>()
        return scores.compactMap { pair in
            let content = notes[pair.0].1.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            return seen.insert(content).inserted ? pair.0 : nil
        }
    }

    // A recognized but malformed instruction remains local.
    static func preference(_ text: String) -> (title: String, value: String, correcting: Bool)? {
        let lower = text.lowercased()
        for phrase in ["my name is ", "call me ", "actually, my name is ", "please call me "] where lower.hasPrefix(phrase) {
            let name = String(text.dropFirst(phrase.count)).trimmingCharacters(in:.whitespacesAndNewlines)
            guard (1...60).contains(name.count),name.allSatisfy({ $0.isLetter || " -’'.".contains($0) }) else { return nil }
            return ("What should I call you?",name,false)
        }
        let prefixes = ["remember my preference:", "correct memory:", "remember my ", "update my ", "correct my ", "change my "]
        guard let prefix = prefixes.first(where: { lower.hasPrefix($0) }) else { return nil }
        let divider = prefix.hasSuffix(":") ? "=" : (prefix == "change my " ? " to " : " is ")
        let payload = String(text.dropFirst(prefix.count))
        guard let split = payload.range(of: divider, options: .caseInsensitive) else {
            return prefix.hasSuffix(":") ? ("", "", false) : nil
        }
        let name = String(payload[..<split.lowerBound]).trimmingCharacters(in: .whitespacesAndNewlines)
        let value = String(payload[split.upperBound...]).trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...100).contains(name.count), (1...2000).contains(value.count), !name.contains(where: \.isNewline) else { return ("","",false) }
        if ["name","my name","preference: name"].contains(name.lowercased()) {
            return ("What should I call you?",value,!prefix.hasPrefix("remember"))
        }
        return (prefix == "correct memory:" ? name : "Preference: " + name, value, !prefix.hasPrefix("remember"))
    }
}

enum FridayStrategy {
    // Corrections arrive newest first. A single edit overrides an exact title.
    // Generalize only when two separate similar titles agree within 20%.
    static func correctedMinutes(_ title:String, corrections:[(String,Int)], generalize:Bool) -> Int? {
        func key(_ text:String) -> String {
            text.lowercased().split(whereSeparator: { $0.isWhitespace }).joined(separator:" ")
        }
        let target = key(title)
        guard !target.isEmpty else { return nil }
        let words = MemoryRelevance.tokens(title)
        var seen = Set<String>()
        var neighbors = [Int]()
        for (name, minutes) in corrections where (1...480).contains(minutes) {
            let candidate = key(name)
            if target == candidate { return minutes }
            guard generalize, words.count >= 3, neighbors.count < 5, seen.insert(candidate).inserted else { continue }
            let other = MemoryRelevance.tokens(candidate)
            let count = words.intersection(other).count
            guard count >= 3, count * 5 >= 3 * words.union(other).count,
                  candidate.split(separator:" ").first == target.split(separator:" ").first else { continue }
            neighbors.append(minutes)
        }
        guard neighbors.count >= 2, let low = neighbors.min(), let high = neighbors.max(), high * 5 <= low * 6 else { return nil }
        return neighbors.sorted()[neighbors.count / 2]
    }

    static func estimatedMinutes(_ title: String, samples: [(String, Int)]) -> Int {
        let tokens = MemoryRelevance.tokens(title)
        let times = samples.filter { (1...480).contains($0.1) && !MemoryRelevance.tokens($0.0).isDisjoint(with: tokens) }.map(\.1).sorted()
        if !times.isEmpty { return times[times.count / 2] }
        if !tokens.isDisjoint(with: ["email", "reply", "call", "book", "pay"]) { return 15 }
        return tokens.isDisjoint(with: ["prepare", "draft", "study", "design", "write", "workout"]) ? 30 : 60
    }

    static func slot(from start: Date, minutes: Int, end: Date, busy: [DateInterval]) -> DateInterval? {
        guard (1...480).contains(minutes) else { return nil }
        let duration = Double(minutes * 60)
        var cursor = start
        for event in busy.sorted(by: { $0.start < $1.start }) where event.end > cursor {
            if cursor.addingTimeInterval(duration) <= event.start { break }
            cursor = event.end
        }
        guard cursor.addingTimeInterval(duration) <= end else { return nil }
        return DateInterval(start: cursor, duration: duration)
    }

    static func model(for prompt: String, catalog: [String]) -> String? {
        let tokens = Set(prompt.lowercased().split(whereSeparator: { !$0.isLetter }).map(String.init))
        let complex = prompt.count > 280 || !tokens.isDisjoint(with: ["compare","tradeoff","analyze","plan","reason","evaluate","explain","debug","calculate","forecast","reconcile","prioritize","dependencies","optimize","audit"])
        let preferred = complex ? ["70b", "120b", "reason", "versatile", "32b"] : ["instant", "8b", "mini", "20b"]
        for key in preferred {
            if let result = catalog.first(where: { model in
                let components = model.lowercased().split { !$0.isLetter && !$0.isNumber }
                return components.contains { String($0) == key }
            }) { return result }
        }
        return catalog.first
    }

    // Only an automatic selection may move to another discovered model.
    // Keep the caller’s retry budget and never replace a partially read answer.
    static func alternateModel(_ current:String?, catalog:[String], automatic:Bool,
                               started:Bool, error:NSError) -> String? {
        guard automatic, !started, let current, catalog.contains(current),
              error.domain == "CompassBackend", [500,502,503,504].contains(error.code) else { return nil }
        return catalog.first { $0 != current }
    }

    static func score(benefit: Int, urgency: Int, cost: Int, risk: Int, cautious: Bool) -> Int {
        3 * benefit + 2 * urgency - cost - (cautious ? 3 : 1) * risk
    }
}

/// The offline scheduler treats every clause as a task title. It cannot dispatch
/// tools or turn generated text into an approved action.
enum FridayAdvisor {
    struct Candidate: Identifiable, Equatable {
        let id: UUID
        let title: String
        let due: Date
        let priority: Int
        let requirements: [UUID]
        let minutes: Int
    }
    struct Allocation: Identifiable {
        let task: Candidate
        let end: Date
        let reason: String
        var id: UUID { task.id }
    }
    struct Schedule {
        var timeline: [Allocation] = []
        var warnings: [String] = []
        var remaining = 0
    }
    static func clauses(_ request: String) -> [String] {
        guard request.utf16.count <= 1800 else { return [] }
        let rows = request.replacingOccurrences(of:#"(?i)\s*,?\s+\b(?:and )?then\b\s+|[;\n]"#,with:"\n",options:.regularExpression)
            .components(separatedBy:"\n").map { $0.trimmingCharacters(in:.whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard (1...15).contains(rows.count), rows.allSatisfy({ $0.count <= 100 && !$0.contains("://") }),
              Set(rows.map { $0.lowercased() }).count == rows.count else { return [] }
        return rows
    }

    static func schedule(_ input:[Candidate], start:Date, budget:Int, pause:Int, focus:String, shortFirst:Bool, busy:[DateInterval] = []) -> Schedule {
        guard (1...1440).contains(budget),(0...60).contains(pause) else {
            return Schedule(warnings:["Review the available time and break settings."])
        }
        let stop = start.addingTimeInterval(Double(budget * 60))
        var cursor = start
        var result = Schedule(remaining:budget)
        var waiting = input
        var finished = Set<UUID>()
        let topic = MemoryRelevance.tokens(focus)
        func rank(_ task:Candidate) -> Int {
            let urgent = task.due.timeIntervalSince(start) < Double(budget * 60)
            let match = !topic.isDisjoint(with:MemoryRelevance.tokens(task.title))
            return (urgent ? 100 : 0) + (match ? 50 : 0) + 10 * min(2,max(0,task.priority)) + (shortFirst && task.minutes <= 20 ? 25 : 0)
        }
        waiting.sort {
            let a = rank($0), b = rank($1)
            return a == b ? $0.due < $1.due : a > b
        }
        while !waiting.isEmpty {
            guard let next = waiting.firstIndex(where:{ finished.isSuperset(of:$0.requirements) }) else {
                result.warnings += waiting.map { "Prerequisite unavailable • " + $0.title }
                break
            }
            let item = waiting.remove(at:next)
            let earliest = cursor.addingTimeInterval(result.timeline.isEmpty ? 0 : Double(pause * 60))
            guard let slot = FridayStrategy.slot(from:earliest,minutes:item.minutes,end:stop,busy:busy) else {
                result.warnings.append("Defer \(item.title) • needs \(item.minutes) min")
                continue
            }
            let end = slot.end
            cursor = end
            if end > item.due { result.warnings.append("At risk • \(item.title) would finish after its deadline") }
            var reasons = [item.requirements.isEmpty ? "ready" : "prerequisites scheduled"]
            if !topic.isDisjoint(with:MemoryRelevance.tokens(item.title)) { reasons.append("matches focus") }
            if item.priority == 2 { reasons.append("high priority") }
            if shortFirst && item.minutes <= 20 { reasons.append("quick win") }
            result.timeline.append(Allocation(task:item,end:end,reason:reasons.joined(separator:", ")))
            finished.insert(item.id)
        }
        // Count only the available tail. Merge overlaps before subtracting time.
        var free:TimeInterval = 0
        for span in busy.sorted(by:{ $0.start < $1.start }) where span.end > cursor && span.start < stop {
            free += max(0,span.start.timeIntervalSince(cursor))
            cursor = min(stop,span.end)
        }
        result.remaining = Int((free + max(0,stop.timeIntervalSince(cursor))) / 60)
        return result
    }

    static func matchesReply(sender:String, subject:String, expected:String, original:String) -> Bool {
        let strip = CharacterSet.whitespacesAndNewlines
        let address = sender.components(separatedBy:"<").last?.components(separatedBy:">").first ?? ""
        let recipient = expected.trimmingCharacters(in:strip).lowercased()
        guard recipient.contains("@"), address.trimmingCharacters(in:strip).lowercased() == recipient else { return false }
        func clean(_ value:String) -> String {
            value.lowercased().replacingOccurrences(of:#"^\s*(?:re:\s*)+"#,with:"",options:.regularExpression).trimmingCharacters(in:strip)
        }
        return !clean(original).isEmpty && clean(subject) == clean(original)
    }
}
