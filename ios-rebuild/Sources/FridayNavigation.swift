import Foundation

enum FridayNavigation {
    // Keep unavailable pins (for example, Watch on the Personal build)
    // when the user reorders visible destinations.
    static func mergingPins(_ visible:[Int],into raw:String,allowed:Set<Int>) -> String {
        var next = visible.filter(allowed.contains).makeIterator()
        var seen = Set<Int>()
        var saved = [Int]()
        for item in raw.split(separator:",") {
            guard let id = Int(item),seen.insert(id).inserted else { continue }
            if !allowed.contains(id) { saved.append(id) }
            else if let replacement = next.next() { saved.append(replacement) }
        }
        while let remaining = next.next() { saved.append(remaining) }
        return saved.map(String.init).joined(separator:",")
    }
    static func uniquePins(_ raw:String,allowed:Set<Int>) -> [Int] {
        var seen = Set<Int>()
        return raw.split(separator:",").compactMap { token -> Int? in
            guard let id = Int(token),allowed.contains(id),seen.insert(id).inserted else { return nil }
            return id
        }
    }
    static func routeAndCommand(_ text:String) -> (String,String)? {
        let input = SpokenAction.normalized(text)
        guard ["open ","go to ","switch to ","navigate to "].contains(where:{ input.lowercased().hasPrefix($0) }),
              let split = input.range(of:" then ",options:.caseInsensitive) else { return nil }
        let first = String(input[..<split.lowerBound]).trimmingCharacters(in:CharacterSet(charactersIn:" ,"))
        let command = String(input[split.upperBound...]).trimmingCharacters(in:.whitespaces)
        guard !command.isEmpty else { return nil }
        return (first,command)
    }
    static func tab(_ text:String) -> Int? {
        let input = SpokenAction.normalized(text).lowercased()
        guard let prefix = ["open ","go to ","take me to ","switch to ","navigate to ","show my ","bring up "].first(where:input.hasPrefix) else { return nil }
        let name = String(input.dropFirst(prefix.count)).replacingOccurrences(of:"^(the |my )",with:"",options:.regularExpression)
        return ["today":0,"life":5,"missions":6,"profile":7,"inbox":8,"intelligence inbox":8,"search":3,"home":0,"home screen":0,"planner":1,"assistant":2,"friday":2,"more":3,"workspaces":3,"settings":4,"app settings":4][name]
    }
    static func matches(_ question:String, entries:[String]) -> [String] {
        func tokens(_ text:String) -> Set<String> {
            let ignored:Set<String> = ["the","and","with","about","was","that","this","when","what","did","for","our","from","you","your","how","can","where","have","are","who","would","should","tell","said","into","like","had","please"]
            return Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 && !ignored.contains($0) })
        }
        let wanted = tokens(question)
        guard !wanted.isEmpty else { return [] }
        var seen = Set<String>()
        var results:[(String,Int,Int)] = []
        for (index,entry) in entries.enumerated() {
            let lines = entry.components(separatedBy:"\n\n")
            for (i,line) in lines.enumerated() {
                let segment = String(line.prefix(600))
                let score = wanted.intersection(tokens(segment)).count
                guard score > 0, seen.insert(segment).inserted else { continue }
                var excerpt = String(segment.prefix(260))
                if line.hasPrefix("user · "), i+1 < lines.count, lines[i+1].hasPrefix("assistant · ") {
                    excerpt += "\n" + lines[i+1].prefix(240)
                }
                results.append((excerpt,score,index))
            }
        }
        results.sort { $0.1 == $1.1 ? $0.2 < $1.2 : $0.1 > $1.1 }
        return results.prefix(30).map { $0.0 }
    }
    static func diagnostics(_ source:String) -> String {
        let rows = source.components(separatedBy:"\n")
        var issues:[String] = []
        for (index,row) in rows.enumerated() {
            if row.hasPrefix("<<<<<<< ") || row.hasPrefix(">>>>>>> ") || row == "=======" {
                issues.append("Merge marker on line \(index+1)")
            }
            if row.contains("<#") && row.contains("#>") { issues.append("Editor placeholder on line \(index+1)") }
            if row.contains("fatalError(") || row.contains("try!") { issues.append("Check crash risk on line \(index+1)") }
        }
        let stats = "\(rows.count) lines · \(source.utf8.count) bytes"
        return stats + (issues.isEmpty ? "\nNo merge markers, editor placeholders or explicit crash patterns found." : "\n" + issues.prefix(8).joined(separator:"\n"))
    }
}

extension FridayNavigation {
    /// Opt-in local route IDs only. Never store titles, queries or field values.
    static func visit(_ id:Int,allowed:Set<Int>,in prefs:UserDefaults) {
        guard allowed.contains(id) else { return }
        func update(_ key:String,unique:Bool,limit:Int) {
            let ids = (prefs.string(forKey:key) ?? "").split(separator:",").compactMap { Int($0) }.filter(allowed.contains)
            guard ids.first != id else { return }
            let prior = unique ? ids.filter { $0 != id } : ids
            prefs.set(([id] + prior.prefix(limit-1)).map(String.init).joined(separator:","),forKey:key)
        }
        if prefs.bool(forKey:"workspace.track") { update("workspace.recent",unique:true,limit:8) }
        if prefs.bool(forKey:"workspace.frequency") { update("workspace.visits",unique:false,limit:40) }
    }
    static func frequent(_ raw:String,allowed:Set<Int>) -> [Int] {
        let ids = raw.split(separator:",").prefix(40).compactMap { Int($0) }.filter(allowed.contains)
        let counts = Dictionary(grouping:ids,by:{ $0 }).mapValues(\.count)
        var seen = Set<Int>()
        let unique = ids.filter { seen.insert($0).inserted && counts[$0,default:0] >= 2 }
        return Array(unique.sorted { counts[$0,default:0] > counts[$1,default:0] }.prefix(8))
    }
}

/// Command codes 0...4 are persisted by earlier App Intents. Keep those
/// meanings separate from the presentation order of the five native tabs.
enum CompassDestination:Int,Identifiable {
    case today, planner, friday, search, settings, life, missions, profile, inbox
    var id:Int { rawValue }
    var primary:Int? {
        switch self {
        case .today:return 0
        case .life:return 1
        case .friday:return 2
        case .missions:return 3
        case .search:return 4
        default:return nil
        }
    }
    var title:String {
        ["Today","Planner","Friday","Search","Settings","Life","Missions","Profile","Inbox"][rawValue]
    }
    static func restored(current:Int,legacy:Int) -> Int {
        if (0...4).contains(current) { return current }
        return Self(rawValue:legacy)?.primary ?? (legacy == 1 ? 1 : 0)
    }
}
