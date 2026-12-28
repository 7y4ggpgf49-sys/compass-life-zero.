import Foundation

enum CommandAliases {
    static func parse(_ text:String) throws -> [String:String] {
        let invalid = NSError(domain:"Compass",code:1,userInfo:[NSLocalizedDescriptionKey:"Use one unique phrase = command per line. Choose a local task, goal, focus timer, Pomodoro or reminder."])
        var result:[String:String] = [:]
        let prefixes = ["add task ","create task ","add goal ","set a local reminder ","set a daily local reminder ","start a ","start pomodoro","set a timer "]
        for line in text.components(separatedBy:.newlines) {
            let value = line.trimmingCharacters(in:.whitespaces)
            if value.isEmpty || value.hasPrefix("#") { continue }
            let parts = value.components(separatedBy:"=").map { $0.trimmingCharacters(in:.whitespaces) }
            guard parts.count == 2, result.count < 100 else { throw invalid }
            let key = parts[0].lowercased(), output = parts[1].lowercased()
            guard (2...80).contains(key.count), (5...200).contains(output.count),
                  !["confirm","cancel","yes","no","stop","approve","delete"].contains(key),
                  !output.contains(";"),!output.contains(" then "),result[key] == nil,
                  prefixes.contains(where:{ output.hasPrefix($0) }) else { throw invalid }
            result[key] = parts[1]
        }
        return result
    }
}
