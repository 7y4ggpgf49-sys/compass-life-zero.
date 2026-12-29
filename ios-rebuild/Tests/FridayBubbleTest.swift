import Foundation

@main enum FridayBubbleTest {
    static func main() {
        for mask in 0..<512 {
            func flag(_ n:Int) -> Bool { mask & (1 << n) != 0 }
            let gate = FridayBubblePolicy(speaking:flag(0),listening:flag(1),working:flag(2),
                touching:flag(3),pinned:flag(4),streaming:flag(5),paused:flag(6),
                explicit:flag(7),voiceOver:flag(8))
            if flag(0) || flag(1) || flag(2) || flag(3) || flag(6) { precondition(!gate.mayClose) }
            else if flag(7) { precondition(gate.mayClose && gate.delay(characters:420) == 0) }
            else {
                precondition(gate.mayClose == !(flag(4) || flag(5) || flag(8)))
                precondition(gate.delay(characters:420) > gate.delay(characters:10))
            }
        }
        precondition(FridayBubblePolicy.duration(speed:1) == 1.5)
        precondition(FridayBubblePolicy.duration(speed:0) == 3)
        precondition(FridayBubblePolicy.particles(density:0.7,conserve:false) > 3000)
        precondition(FridayBubblePolicy.particles(density:1,conserve:true) < 1000)
        print("512 Friday bubble interaction combinations, duration and particle limits passed")
    }
}
