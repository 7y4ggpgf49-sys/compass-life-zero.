import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

/// Positions and velocities are in global points and points per second.
/// Clamped substeps prevent a delayed frame from launching the orb across a page.
struct FridayFlight {
    var position:CGPoint
    var velocity = CGPoint.zero
    var target:CGPoint
    var orbit:CGPoint?
    var angle:CGFloat = 0
    var clockwise:CGFloat = 1
    var speed:CGFloat { hypot(velocity.x,velocity.y) }

    init(_ start:CGPoint) { position = start; target = start }

    mutating func park(in bounds:CGRect) {
        self = FridayFlight(SingularityPolicy.clamp(position,bounds))
    }

    mutating func steer(_ goal:CGPoint) {
        target = goal
        orbit = nil
    }

    mutating func step(_ interval:Double, bounds:CGRect, rate:CGFloat) {
        let scale = min(2,max(0.25,rate))
        var remaining = CGFloat(min(0.05,max(0,interval)))
        while remaining > 0 {
            let dt = min(remaining,CGFloat(1)/120)
            remaining -= dt
            if let orbit {
                angle += clockwise * dt * 1.6 * scale
                target = SingularityPolicy.clamp(CGPoint(x:orbit.x+78*cos(angle),y:orbit.y+78*sin(angle)),bounds)
            }
            let dx = target.x-position.x, dy = target.y-position.y
            let distance = hypot(dx,dy)
            if orbit == nil && distance < 0.25 && speed < 1 {
                position = SingularityPolicy.clamp(target,bounds)
                velocity = .zero
                return
            }
            let gain = 3.8 * scale
            let acceleration = gain*gain
            let ax = dx*acceleration - 1.8*gain*velocity.x
            let ay = dy*acceleration - 1.8*gain*velocity.y
            let impulse = min(1,710*scale/max(1,hypot(ax,ay)))*dt
            velocity.x += ax*impulse
            velocity.y += ay*impulse
            let factor = min(1,155*scale/max(1,speed))
            velocity.x *= factor
            velocity.y *= factor
            let next = CGPoint(x:position.x+velocity.x*dt,y:position.y+velocity.y*dt)
            position = SingularityPolicy.clamp(next,bounds)
            if next.x != position.x { velocity.x = 0 }
            if next.y != position.y { velocity.y = 0 }
        }
    }
}
