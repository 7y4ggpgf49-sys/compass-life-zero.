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
        return (prefix == "correct memory:" ? name : "Preference: " + name, value, !prefix.hasPrefix("remember"))
    }
}
