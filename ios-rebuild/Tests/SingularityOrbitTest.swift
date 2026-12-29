import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

@main enum SingularityOrbitTest {
    static func main() {
        var clock = SingularityClock()
        clock.set(rate:1.5,at:100)
        precondition(clock.value(at:110) == 15)
        clock.set(rate:0,at:110)
        precondition(clock.value(at:900) == 15)
        clock.set(rate:0.5,at:900)
        precondition(clock.value(at:910) == 20)
        let start = ProcessInfo.processInfo.systemUptime
        var checksum = 0.0
        let frames = 3600
        for i in 0..<frames {
            let t = Double(i)/60
            for seed in SingularityOrbits.seeds {
                let orbit = SingularityOrbits.Orbit(seed,time:t,pitch:0.25+0.09*sin(t),energy:0.5+0.5*cos(t))
                for delay in [0.0,0.04,0.08] {
                    let point = orbit.point(delay)
                    precondition(point.distanceSquared.isFinite && point.distanceSquared < 1.0)
                    checksum += point.x+point.y+point.depth
                }
            }
        }
        precondition(checksum.isFinite && abs(checksum)>0.1)
        precondition(SingularityOrbits.budget(diameter:80,lowPower:false)==SingularityOrbits.seeds.count)
        precondition(SingularityOrbits.budget(diameter:80,lowPower:true)<20)
        let elapsed = ProcessInfo.processInfo.systemUptime-start
        print("Orbit math for \(frames) frames • \(elapsed*1000/Double(frames)) ms/frame • checksum \(checksum)")
    }
}
