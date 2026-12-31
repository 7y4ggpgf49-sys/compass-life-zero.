import Foundation

@main enum FlightTest {
    static func main() {
        let bounds = CGRect(x:20,y:100,width:370,height:680)
        let start = CGPoint(x:30,y:130),goal = CGPoint(x:330,y:730)
        let obstacle = CGRect(x:100,y:185,width:160,height:360)
        for rate:CGFloat in [0.5,1,2] {
            for hz in [30,60,120] {
                var f = FridayFlight(start)
                let dt = 1/Double(hz)
                for _ in 0..<300 { f.step(dt,rate:rate) }
                precondition(f.position == start && !f.moving)
                f.request(goal,reason:.guidance,bounds:bounds,diameter:48,avoiding:[obstacle])
                precondition(f.phase == .compressing)
                for _ in 0..<(hz*18) {
                    let last = f.position
                    f.step(dt,rate:rate)
                    if last != f.position {
                        precondition(f.compression == 1 && (last.x == f.position.x || last.y == f.position.y))
                        precondition(hypot(f.position.x-last.x,f.position.y-last.y) <= dt*640*rate+0.001)
                    }
                    precondition(!obstacle.insetBy(dx:-28,dy:-28).contains(f.position))
                }
                precondition(f.position == goal && f.velocity == .zero && !f.moving && f.compression == 0)
                f.request(start,reason:.workspace,bounds:bounds,diameter:48,avoiding:[])
                for _ in 0..<hz/2 { f.step(dt,rate:rate) }
                let before = f.position
                f.step(90,rate:rate)
                precondition(hypot(before.x-f.position.x,before.y-f.position.y) < 65)
                f.request(start,reason:.clearance,bounds:bounds,diameter:48,avoiding:[CGRect(x:0,y:320,width:430,height:25)])
                precondition(f.target == f.position)
            }
        }
        let barrier = CGRect(x:5,y:240,width:150,height:24)
        let path = FridayFlight.route(start,CGPoint(x:30,y:560),in:bounds,diameter:48,avoiding:[barrier])
        precondition(path.count==3)
        print("PASS • idle, compression, swept clearance, replan, suspension, route refusal and recovery at 30/60/120 Hz")
    }
}
