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
        let normalized = words(question)
        let tokens = normalized.split(separator:" ")
        var terms = Set(tokens.map(String.init).filter { $0.count >= 3 }).subtracting(stop)
        // Short names and codes are useful as deliberate standalone searches.
        // Do not treat a common two-letter word as meaningful personal context.
        if tokens.count == 1,normalized.count == 2,
           !["am","an","as","at","be","by","do","he","if","in","is","it","me","my","of","on","or","so","to","us","we"].contains(normalized) {
            terms.insert(normalized)
        }
        guard !terms.isEmpty,limit > 0 else { return [] }
        let phrase = tokens.count > 1 && normalized.count <= 400 ? " " + normalized + " " : nil
        var ranked:[(score:Int,excerpt:String)] = []
        // Keep at most limit excerpts. Scan the entire record with bounded
        // overlapping windows so a match deep inside a long turn is visible.
        for row in rows {
            var part = row[...]
            while !part.isEmpty {
                if Task.isCancelled { return [] }
                let window = part.prefix(400)
                let separator = window.range(of:"\n\n")
                let excerpt = String(part[..<(separator?.lowerBound ?? window.endIndex)])
                let candidate = words(excerpt)
                var score = terms.intersection(candidate.split(separator:" ").map(String.init)).count
                // Exact ordered phrases outrank scattered matches, while ties
                // keep the original source ordering supplied by the caller.
                if let phrase,score == terms.count,(" "+candidate+" ").contains(phrase) {
                    score += 1
                }
                if score > 0 && !ranked.contains(where:{ $0.excerpt == excerpt }) {
                    let index = ranked.firstIndex(where:{ $0.score < score }) ?? ranked.count
                    if index < limit {
                        ranked.insert((score,excerpt),at:index)
                        if ranked.count > limit { ranked.removeLast() }
                    }
                }
                if let separator { part = part[separator.upperBound...] }
                else if window.endIndex == part.endIndex { break }
                else { part = part.dropFirst(340) }
            }
        }
        return ranked.map(\.excerpt)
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

extension FridayDialogue {
    enum FollowUp:Equatable {
        case decline, discuss, resume, planner, goals, focusLength, taskTime
    }

    /// A conversational yes never grants approval. Pending proposals are handled
    /// exclusively by the existing explicit approval flow.
    static func followUp(_ reply:String,after question:String,topic:String?,pending:Bool) -> FollowUp? {
        guard !pending,question.trimmingCharacters(in:.whitespacesAndNewlines).hasSuffix("?") else { return nil }
        let normalized = words(reply)
        if ["no","no thanks","not now","maybe later"].contains(normalized) { return .decline }
        guard ["yes","yes please","yeah","sure","okay","ok","sounds good","go ahead"].contains(normalized) else { return nil }
        switch topic {
        case "conflict": return .planner
        case "gap": return .focusLength
        case "progress","goal": return .goals
        case "task": return .taskTime
        case "hello" where question.contains("saved conversation"): return .resume
        default: return .discuss
        }
    }

    static func localFollowUp(_ reply:String,turn:Int) -> String {
        let tokens = Set(words(reply).split(separator:" ").map(String.init))
        if !tokens.isDisjoint(with:["tired","exhausted","overwhelmed","stressed"]) {
            return "That sounds like a lot. Would it help to pick just one thing to tackle?"
        }
        if !tokens.isDisjoint(with:["great","good","happy","excited"]) {
            return "What’s been the best part so far?"
        }
        if !tokens.isDisjoint(with:["bad","rough","hard","sad","lonely"]) {
            return "I’m sorry it’s been hard. What’s been weighing on you?"
        }
        if turn >= 2 { return "Would you like to turn part of that into a task, or leave it here for now?" }
        let fragment = reply.split(whereSeparator:\.isWhitespace).prefix(8).joined(separator:" ")
        return "When you say “\(String(fragment.prefix(70)))”, what stands out most to you?"
    }
}

import Observation

// Observed through LivingFriday. A bubble touch must not publish a global
// workspace change. SwiftUI subscribes only to properties actually read.
@Observable final class FridayPanelState {
    var text = ""
    var sweeping = false
    var absorbing = false
    var bubblePinned = false
    var dismissRequested = false
    var streaming = false
    var touchingBubble = false
    var lastBubble = ""
    var burst = UUID()
}

// The short-lived activity accent changes during navigation and expires a
// second later. Only views displaying it should depend on those changes.
@Observable final class FridayActivityState<Value:Equatable> {
    private(set) var current:Value
    init(_ initial:Value) { current = initial }
    @discardableResult func transition(to value:Value) -> Bool {
        guard value != current else { return false }
        current = value
        return true
    }
}

@Observable final class FridayNavigationState {
    var openRequest = UUID()
    var backRequest = UUID()
    var origin:String?
    var area = "Home"
    var expanded = false
    var menu = false
    var direct = false
    var keyboardReply = false
    var hiddenUntil:Date?
    var awake = UserDefaults.standard.object(forKey:"friday.startup") as? Bool ?? true
}
