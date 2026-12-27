import Foundation

enum LocalIntent: Equatable {
    case tasks([String],Bool), goal(String), memory(String), today, help, online
    case update(String, String)
    static func parse(_ input: String) -> LocalIntent {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = text.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".?!"))
        if ["my day","today","morning briefing","what's on my schedule","show my tasks"].contains(lower) { return .today }
        for (prefix, action) in [("complete task ", "complete"), ("reopen task ", "reopen"), ("move task to tomorrow ", "tomorrow")] where lower.hasPrefix(prefix) {
            let title = String(text.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
            return title.isEmpty ? .help : .update(title, action)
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
        return .online
    }
}
