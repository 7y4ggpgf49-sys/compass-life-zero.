import Foundation

/// A bubble is only a presentation of a message. The chat archive owns the message.
struct FridayBubblePolicy:Equatable {
    let speaking, listening, working, touching, pinned, streaming, paused, explicit, voiceOver:Bool
    var mayClose:Bool {
        guard !paused,!touching,!listening,!working,!speaking else { return false }
        return explicit || (!pinned && !streaming && !voiceOver)
    }
    func delay(characters:Int) -> Double {
        explicit ? 0 : max(14,Double(characters)/12 + 3)
    }
    static func duration(speed:Double) -> Double { 1.5 / min(2,max(0.5,speed)) }
    static func particles(density:Double,conserve:Bool) -> Int {
        Int((conserve ? 850.0 : 5200.0)*min(1,max(0,density)))
    }
}
