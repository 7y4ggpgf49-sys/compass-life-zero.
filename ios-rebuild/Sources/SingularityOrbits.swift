import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// A monotonic local timebase decouples orbital motion from audio samples,
/// view updates and changes to wall-clock time.
struct SingularityClock {
    private var accumulated = 0.0
    private var anchor = ProcessInfo.processInfo.systemUptime
    private var rate = 0.0
    func value(at uptime:Double) -> Double {
        accumulated + max(0,uptime-anchor) * rate
    }
    mutating func set(rate next:Double,at uptime:Double) {
        accumulated = value(at:uptime)
        anchor = uptime
        rate = next
    }
}

enum SingularityOrbits {
    struct Seed {
        let phase, radius, speed, node, inclination, brightness:Double
        init(_ index:Int) {
            let i = Double(index+1)
            func fraction(_ x:Double) -> Double { x-floor(x) }
            phase = i * 2.39996323
            radius = 0.46 + 0.48*fraction(i*0.61803399)
            speed = (0.63 + 0.44*fraction(i*0.89247))/pow(radius,1.5)
            node = (fraction(i*0.13243)-0.5) * (index.isMultiple(of:4) ? 2.3 : 0.42)
            inclination = (fraction(i*0.32239)-0.35) * (index.isMultiple(of:3) ? 1.25 : 0.45)
            brightness = fraction(i*0.75487766)
        }
    }
    static let seeds = (0..<42).map(Seed.init)

    struct Projection {
        let x,y,depth: Double
        var distanceSquared:Double { x*x+y*y }
    }

    /// Unit orbital plane projected onto the viewer. Positive depth is near.
    struct Orbit {
        let theta, radius, speed, cosNode, sinNode, sinPitch, cosPitch:Double
        init(_ seed:Seed,time:Double,pitch:Double,energy:Double) {
            speed = seed.speed
            theta = seed.phase + time*speed
            radius = seed.radius * (0.97 + 0.03*energy)
            cosNode = cos(seed.node)
            sinNode = sin(seed.node)
            sinPitch = sin(pitch + seed.inclination)
            cosPitch = cos(pitch + seed.inclination)
        }
        func point(_ delay:Double = 0) -> Projection {
            let angle = theta-delay*speed
            let a = radius*cos(angle)
            let b = radius*sin(angle)
            let depth = b*cosPitch
            let perspective = 1/(1-0.12*depth)
            let x = a*perspective
            let y = b*sinPitch*perspective
            return Projection(x:x*cosNode-y*sinNode,y:x*sinNode+y*cosNode,depth:depth)
        }
    }

    static func budget(diameter:Double,lowPower:Bool) -> Int {
        if lowPower { return 12 }
        return diameter < 50 ? 22 : diameter < 70 ? 32 : 42
    }
}
