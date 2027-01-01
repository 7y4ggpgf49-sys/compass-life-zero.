import Foundation

/// The vocabulary, routing policy and pure operations are kept independent of
/// SwiftUI so a command entered from a chip has exactly the same interpretation.
enum FridayRegistry {
    enum Area: String, CaseIterable {
        case navigation, calendar, tasks, goals, reminders, finances, health, workouts, memory
        case research, agents, studio, documents, tools, settings, notifications, focus, workflows
    }
    struct Entry {
        let area: Area
        let workspace: Int
        let title: String
        let summary: String
        let example: String
        let aliases: [String]
        init(_ area:Area,_ workspace:Int,_ title:String,_ summary:String,_ example:String,_ aliases:[String]) {
            self.area = area
            self.workspace = workspace
            self.title = title
            self.summary = summary
            self.example = example
            self.aliases = aliases
        }
    }
    static let entries: [Entry] = [
        Entry(.navigation,66,"Command guide","List Friday commands","Show pinned pages",["home","more","assistant","friday","navigation","friday commands","friday command center"]),
        Entry(.calendar,17,"Calendar","Check today's calendar","Check tomorrow's calendar",["calendar comparison","adaptive schedule","planner"]),
        Entry(.tasks,15,"Tasks","List urgent tasks","Scan for problems",["workload","task list","offline coach","daily review"]),
        Entry(.goals,16,"Goals","Check goal progress","List overdue goals",["milestones","progress and habits","growth"]),
        Entry(.reminders,18,"Reminders","Check Compass reminders","Check Apple reminders",["reminder list"]),
        Entry(.finances,21,"Finances","Check spending today","Check this month's budget",["finance","money","bills","bill outlook","budget","money history","csv transactions"]),
        Entry(.health,8,"Daily log","Check wellness today","Check hydration today",["health","health log","wellness","apple health","money and wellness","daily trends"]),
        Entry(.workouts,27,"Health coach","Check weekly training","Check training today",["workouts","workout","training","fitness","apple watch"]),
        Entry(.memory,19,"Memory","Check memory status","List memory topics",["memory audit","related memories","saved chats"]),
        Entry(.research,36,"Evidence notebook","Check research notes","Show recent findings",["research notes","research","research and free ai","monitoring"]),
        Entry(.agents,3,"Local specialists","Check agent reports","List unfinished missions",["specialists","agents","missions"]),
        Entry(.studio,9,"Studio","List studio drafts","Read latest draft",["creative studio","graphics"]),
        Entry(.documents,32,"Documents","List indexed documents","Open document editor",["document library","documents and spreadsheets","photos and pdf"]),
        Entry(.tools,4,"Tools","List available tools","Calculate 15 percent of 80",["utilities","saved shortcuts"]),
        Entry(.settings,57,"Action permissions","Check Friday permissions","Open diagnostics",["settings","friday settings","permissions and diagnostics","private ai connection","compass code"]),
        Entry(.notifications,53,"Focus and alerts","Check notification status","List upcoming alerts",["notifications","alerts","notification center"]),
        Entry(.focus,67,"Focus sessions","Check focus timer","Check focus totals",["focus","focus timer","pomodoro"]),
        Entry(.workflows,25,"Routines","Check background workflows","List paused routines",["background workflows","workflows","workflow recovery","automation"])
    ]

    enum Request: Equatable {
        case nextMove, reviewTime(Int)
        case summary(Area)
        case secondary(Area)
        case destination(Int)
        case pin(Int,Bool)
        case capture(Area,String)
        case find(Area,String)
        case timer(Bool)
        case markLatest
        case routine(String,Bool)
        case calculate(String)
        case help(String)
    }

    static func normalized(_ input:String) -> String {
        input.trimmingCharacters(in:.whitespacesAndNewlines)
            .replacingOccurrences(of:#"(?i)^(?:hey[ ,]+)?friday[ ,.!:]+|[?!]+$"#,with:"",options:.regularExpression)
            .replacingOccurrences(of:#"(?i)^(?:(?:can|could|would|will) you |please )+"#,with:"",options:.regularExpression)
            .trimmingCharacters(in:.whitespacesAndNewlines)
    }
    static func entry(for context:String?) -> Entry? {
        guard let context else { return nil }
        let name = context.lowercased().trimmingCharacters(in:.whitespaces)
        return entries.first { $0.title.lowercased() == name || $0.aliases.contains(name) }
    }
    static func quickCommands(for context:String?) -> [String] {
        let item = entry(for:context) ?? entries[0]
        return [item.summary,item.example,"Open " + item.title]
    }
    static func hint(for context:String?) -> String {
        guard let item = entry(for:context) else { return "Try “List Friday commands” or “Check focus timer”." }
        return "Try “\(item.summary)” or “\(item.example)”."
    }

    static func resolve(_ raw:String, context:String? = nil, routes:[Int:String] = [:]) -> Request? {
        let text = normalized(raw)
        let key = text.lowercased().trimmingCharacters(in:CharacterSet(charactersIn:"."))
        if ["what should i do next","what is my next move","check my next move"].contains(key) { return .nextMove }
        if key == "review my week" { return .reviewTime(7) }
        if key == "review my last 30 days" { return .reviewTime(30) }
        // Only the compiled-in workspace list may supply route IDs.
        for prefix in ["open ","pin ","unpin "] where key.hasPrefix(prefix) {
            var target = String(key.dropFirst(prefix.count))
            if target == "this page",let context, prefix != "open " { target = context.lowercased() }
            let exact = routes.filter { $0.value.lowercased() == target }
            if exact.count == 1,let id = exact.first?.key {
                return prefix == "open " ? .destination(id) : .pin(id,prefix == "pin ")
            }
            if exact.count > 1 { return .help("Choose the exact destination in More.") }
        }
        let current = entry(for:context)
        if ["summarize this page","check this page","summarize this workspace"].contains(key) {
            guard let current else { return .help("Name a page or allow page context first.") }
            return .summary(current.area)
        }
        if ["what can i do here","help with this page"].contains(key) { return .help(hint(for:context)) }
        if key == "open document editor" { return .destination(6) }
        if key == "open diagnostics" { return .destination(61) }
        for item in entries {
            if key == item.summary.lowercased() { return .summary(item.area) }
            if key == "open " + item.title.lowercased() { return .destination(item.workspace) }
            if key == item.example.lowercased() && item.area != .tools && item.area != .tasks { return .secondary(item.area) }
        }
        if key == "scan for problems" { return .secondary(.tasks) }
        if key == "show pinned pages" { return .secondary(.navigation) }
        if ["pause timer","pause focus","pause focus timer"].contains(key) { return .timer(true) }
        if ["resume timer","resume focus","resume focus timer"].contains(key) { return .timer(false) }
        if key == "mark latest alert read" { return .markLatest }
        if key == "pin this page" || key == "unpin this page" {
            guard let current, current.title.lowercased() == context?.lowercased() else { return .help("Name the workspace to pin or unpin.") }
            return .pin(current.workspace,key.hasPrefix("pin "))
        }
        for prefix in ["pin ","unpin ","open "] where key.hasPrefix(prefix) {
            let target = String(key.dropFirst(prefix.count))
            if prefix == "open ", let id = deepLink(target) { return .destination(id) }
            if let item = entries.first(where:{ $0.title.lowercased() == target }), prefix != "open " {
                return .pin(item.workspace,prefix == "pin ")
            }
        }
        if key.hasPrefix("calculate ") { return .calculate(String(key.dropFirst(10))) }
        for prefix in ["pause routine ","resume routine "] where key.hasPrefix(prefix) {
            return .routine(String(text.dropFirst(prefix.count)),prefix == "pause routine ")
        }
        let writes:[(String,Area)] = [
            ("save research note ",.research),("save evidence note ",.research),("index document ",.documents),
            ("save health note ",.health),("record workout ",.workouts),("save studio note ",.studio),
            ("save memory ",.memory),("add goal named ",.goals),("add task named ",.tasks)
        ]
        let searches:[(String,Area)] = [
            ("find tasks matching ",.tasks),("find goals matching ",.goals),("find memory matching ",.memory),
            ("find research matching ",.research),("find reports matching ",.agents),
            ("find documents matching ",.documents),("find drafts matching ",.studio)
        ]
        for (prefix,area) in writes + searches where key.hasPrefix(prefix) {
            let body = String(text.dropFirst(prefix.count)).trimmingCharacters(in:.whitespacesAndNewlines)
            guard !body.isEmpty && body.count <= 1500 else { return .help("Use 1–1,500 characters.") }
            if prefix.hasPrefix("find ") { return .find(area,body) }
            if area == .tasks || area == .goals { return nil } // Existing batched parser owns tasks and goals.
            return .capture(area,body)
        }
        return nil
    }

    /// Only an in-app destination can be encoded. No action or arguments.
    static func deepLink(_ value:String) -> Int? {
        let prefix = "compass://workspace/"
        guard value.hasPrefix(prefix), let id = Int(value.dropFirst(prefix.count)), id > 0, value == prefix + String(id) else { return nil }
        return id
    }

    static func calculate(_ expression:String) -> Double? {
        let words = expression.lowercased().replacingOccurrences(of:" percent of ",with:" % ")
            .replacingOccurrences(of:" divided by ",with:" / ")
            .replacingOccurrences(of:" times ",with:" * ")
            .replacingOccurrences(of:" plus ",with:" + ")
            .replacingOccurrences(of:" minus ",with:" - ")
            .split(separator:" ")
        guard words.count == 3, let lhs = Double(words[0]), let rhs = Double(words[2]), lhs.isFinite, rhs.isFinite else { return nil }
        let result:Double
        switch words[1] {
        case "+": result = lhs + rhs
        case "-": result = lhs - rhs
        case "*","x": result = lhs * rhs
        case "/": guard rhs != 0 else { return nil }; result = lhs / rhs
        case "%": result = lhs / 100 * rhs
        default: return nil
        }
        return result.isFinite ? result : nil
    }
}

extension FridayRegistry {
    static func workoutMinutes(_ input:String) -> Int? {
        let parts = input.lowercased().split(separator:" ")
        guard parts.count == 2, ["minute","minutes","min"].contains(String(parts[1])),
              let minutes = Int(parts[0]), (1...720).contains(minutes) else { return nil }
        return minutes
    }
    static func pinList(_ raw:String,id:Int,adding:Bool) -> String {
        var ids = raw.split(separator:",").compactMap { Int($0) }.filter { $0 != id }
        if adding { ids.append(id) }
        return ids.map(String.init).joined(separator:",")
    }
}
