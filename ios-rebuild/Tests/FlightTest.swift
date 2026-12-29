import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

@main enum FlightTest {
    static func main() {
        let bounds = CGRect(x:20,y:100,width:370,height:680)
        let start = CGPoint(x:30,y:130)
        let goal = CGPoint(x:330,y:730)
        for rate:CGFloat in [0.5,1,2] {
            for hz in [30,60,120] {
                var f = FridayFlight(start)
                f.steer(goal)
                f.step(1.0/Double(hz),bounds:bounds,rate:rate)
                precondition(f.speed > 0 && f.speed < 155*rate)
                for _ in 0..<(hz*18) {
                    f.step(1.0/Double(hz),bounds:bounds,rate:rate)
                    precondition(f.speed <= 155.01*rate && f.position.x.isFinite)
                }
                precondition(f.position == goal && f.speed == 0)
                f.orbit = CGPoint(x:200,y:400)
                for _ in 0..<(hz*6) {
                    f.step(1.0/Double(hz),bounds:bounds,rate:rate)
                    precondition(bounds.contains(f.position))
                }
                precondition(f.speed > 1)
                let velocity = f.velocity
                f.steer(start)
                precondition(f.velocity == velocity && f.orbit == nil)
                let last = f.position
                f.step(90,bounds:bounds,rate:rate)
                precondition(hypot(f.position.x-last.x,f.position.y-last.y) < 16)
            }
        }
        print("Flight acceleration, damping, orbit, steering and suspension at 30/60/120 Hz passed")
    }
}
