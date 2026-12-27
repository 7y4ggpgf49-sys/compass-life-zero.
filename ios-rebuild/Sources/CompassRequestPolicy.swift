import Foundation

enum CompassRequestPolicy {
    static func transient(_ error: NSError) -> Bool {
        if error.domain == "CompassBackend" { return [408,429,500,502,503,504].contains(error.code) }
        return error.domain == NSURLErrorDomain && [NSURLErrorTimedOut, NSURLErrorNetworkConnectionLost, NSURLErrorCannotConnectToHost].contains(error.code)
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
    static func split(_ request: String) -> [String] {
        request.replacingOccurrences(of: " and then ", with: ";", options: .caseInsensitive)
            .replacingOccurrences(of: ", then ", with: ";", options: .caseInsensitive)
            .components(separatedBy: CharacterSet(charactersIn: ";\n"))
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }
    static func requestNeedsServer(_ text: String) -> Bool {
        let lower = text.lowercased()
        return text.count > 1800 || ["latest","news","weather","look up","research","right now","current price","online","search the web","sources","today's score","live data"].contains { lower.contains($0) }
    }
}
