import Foundation

/// A bubble is only a presentation of a message. The chat archive owns the message.
struct FridayBubblePolicy:Equatable {
    let speaking, listening, working, touching, pinned, streaming, paused, explicit, voiceOver:Bool
    var mayClose:Bool {
        guard !paused,!touching,!listening,!working,!speaking else { return false }
        return explicit || (!pinned && !streaming && !voiceOver)
    }
    static func readingTicks(_ seconds:Double) -> Int {
        guard seconds.isFinite,seconds > 0 else { return 0 }
        return Int((min(3600,seconds)*2).rounded(.up))
    }
    func delay(characters:Int,minimum:Int = 14) -> Double {
        let seconds = [14,30,60,120].contains(minimum) ? minimum : 14
        return explicit ? 0 : max(Double(seconds),Double(characters)/12 + 3)
    }
    static func duration(speed:Double) -> Double { 1.5 / min(2,max(0.5,speed)) }
    static func particles(density:Double,conserve:Bool) -> Int {
        Int((conserve ? 850.0 : 5200.0)*min(1,max(0,density)))
    }
}

extension FridayBubblePolicy {
    // Work in extended grapheme clusters. The presentation cursor never edits chat history.
    static func passage(_ text:String,from cursor:Int,limit:Int) -> (value:String,next:Int?) {
        let rest = text.dropFirst(max(0,cursor))
        let cap = max(1,limit)
        var part = rest.prefix(cap)
        if part.endIndex == rest.endIndex { return (String(part),nil) }
        if let split = part.lastIndex(where:{ $0.isWhitespace }),
           part.distance(from:part.startIndex,to:split) >= cap/2 {
            part = rest[...split]
        }
        return (String(part),cursor + part.count)
    }
    var canAdvance:Bool { !paused && !touching && !pinned && !listening && !voiceOver && !explicit }
}
