import Foundation

enum FridayDialogue {
    static func words(_ value:String) -> String {
        value.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator:" ")
    }
    // Only a wake phrase can cut playback. Never feed playback transcripts to the command parser.
    static func interruption(_ input:String,output:String) -> Bool {
        let heard = " " + words(input) + " "
        let spoken = " " + words(output) + " "
        return ["friday wait","friday pause","friday hold on","friday stop","friday let me talk"].contains {
            heard.hasSuffix(" " + $0 + " ") && !spoken.contains(" " + $0 + " ")
        }
    }
    static func preference(_ phrase:String) -> (String,Int,String)? {
        switch words(phrase) {
        case "be more playful","more jokes","more humor": return ("friday.style.wit",2,"I’ll be more playful.")
        case "less humor","no more jokes","less sarcasm": return ("friday.style.wit",0,"I’ll keep it straightforward.")
        case "give me fewer suggestions","fewer recommendations": return ("friday.initiative.recommend",-1,"I’ll be more selective with suggestions.")
        case "give me more suggestions","more recommendations": return ("friday.initiative.recommend",1,"I’ll offer more suggestions within your daily limit.")
        case "talk to me less often": return ("friday.initiative.interval",120,"I’ll leave at least two hours between conversations.")
        case "talk to me more often": return ("friday.initiative.interval",30,"I’ll leave at least thirty minutes between conversations.")
        default: return nil
        }
    }
    static func relevant(_ question:String,rows:[String],limit:Int = 3) -> [String] {
        let stop:Set<String> = ["your","this","that","they","what","about","with","have","from","would","when","there","assistant","user"]
        let terms = Set(words(question).split(separator:" ").map(String.init).filter { $0.count >= 3 }).subtracting(stop)
        var seen = Set<String>()
        var ranked:[(Int,Int,String)] = []
        for (index,row) in rows.enumerated() {
            for part in row.components(separatedBy:"\n\n") {
                let excerpt = String(part.prefix(400))
                guard !excerpt.isEmpty,seen.insert(excerpt).inserted else { continue }
                let score = terms.intersection(words(excerpt).split(separator:" ").map(String.init)).count
                if score > 0 { ranked.append((score,index,excerpt)) }
            }
        }
        return ranked.sorted { a,b in
            if a.0 != b.0 { return a.0 > b.0 }
            return a.1 != b.1 ? a.1 < b.1 : a.2 < b.2
        }.prefix(max(0,limit)).map { $0.2 }
    }

    static func starter(period:String,weekday:String,playful:Bool,previous:String?) -> String {
        var questions = ["What would make this \(weekday) a good one for you?",
                         "What’s been on your mind this \(period)?",
                         "If you had an hour to yourself this \(period), what would you do with it?",
                         "What’s something small that surprised you lately?"]
        if playful {
            questions += ["I’ve been circling the same thought all \(period). What’s the best excuse for a break?",
                          "If \(weekday) had a soundtrack, what would be playing right now?"]
        }
        return questions.filter { $0 != previous }.randomElement() ?? questions[0]
    }
}
