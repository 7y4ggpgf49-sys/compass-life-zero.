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
        guard value.utf16.count <= 900 else { return [] }
        let parts = value.replacingOccurrences(of:#"(?i)\s*,?\s+\b(?:and )?then\b\s+|\s*;\s*"#,with:"\n",options:.regularExpression)
            .components(separatedBy:"\n").map { $0.trimmingCharacters(in:.whitespacesAndNewlines) }
        return validatedChain(parts)
    }

    static func validatedChain(_ titles: [String]) -> [String] {
        let parts = titles.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard (2...6).contains(parts.count),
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
