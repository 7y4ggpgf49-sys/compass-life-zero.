import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

enum SingularityMood:String,CaseIterable {
    case curiosity, idle, greeting, listening, thinking, speaking, working, observing, celebrating, warning, sleeping, following, researching, approval, recovering
}

struct SingularityPolicy {
    static func keyboardEdge(_ frame:CGRect,in bounds:CGRect) -> CGFloat {
        let overlap = frame.intersection(bounds)
        return overlap.isNull || overlap.isEmpty ? .greatestFiniteMagnitude : overlap.minY
    }
    static func mood(listening:Bool,speaking:Bool,busy:Bool,working:Bool,sleeping:Bool,event:SingularityMood,research:Bool = false,approval:Bool = false) -> SingularityMood {
        if listening { return .listening }
        if speaking { return .speaking }
        if busy && research { return .researching }
        if approval && !busy && !sleeping { return .approval }
        if busy { return working ? .working : .thinking }
        return sleeping ? .sleeping : event
    }
    static func bounds(_ rect:CGRect,diameter:CGFloat,keyboard:CGFloat) -> CGRect {
        let inset = max(44,diameter)/2 + 6
        let top = rect.minY + 55 + inset
        let bottom = min(rect.maxY-66, keyboard-12) - inset
        return CGRect(x:rect.minX+inset,y:min(top,max(rect.minY+inset,bottom)),
                      width:max(0,rect.width-2*inset),height:max(0,bottom-top))
    }
    static func clamp(_ point:CGPoint,_ rect:CGRect) -> CGPoint {
        CGPoint(x:max(rect.minX,min(point.x,rect.maxX)),y:max(rect.minY,min(point.y,rect.maxY)))
    }
    static func place(_ point:CGPoint, within bounds:CGRect, diameter:CGFloat, avoiding obstacles:[CGRect]) -> CGPoint {
        let start = clamp(point,bounds)
        let r = max(44,diameter)/2 + 5
        func available(_ p:CGPoint) -> Bool {
            let circle = CGRect(x:p.x-r,y:p.y-r,width:r*2,height:r*2)
            return !obstacles.contains(where:{ $0.intersects(circle) })
        }
        if available(start) { return start }
        var best:CGPoint?
        var distance = CGFloat.infinity
        for step in 0...12 {
            let y = bounds.minY + bounds.height*CGFloat(step)/12
            for x in [bounds.minX,bounds.maxX,bounds.midX,bounds.minX+bounds.width*0.25,bounds.maxX-bounds.width*0.25] {
                let p = CGPoint(x:x,y:y)
                let d = hypot(x-start.x,y-start.y)
                if d < distance && available(p) { best = p; distance = d }
            }
        }
        return best ?? CGPoint(x:start.x < bounds.midX ? bounds.minX : bounds.maxX,y:start.y)
    }
    /// Park beside the visible landmark without sitting on its text.
    static func beside(_ rect:CGRect,from p:CGPoint,in bounds:CGRect,diameter:CGFloat,avoiding obstacles:[CGRect]) -> CGPoint {
        let clearance = max(44,diameter)/2 + 9
        let edges = [CGPoint(x:rect.minX-clearance,y:rect.midY),CGPoint(x:rect.maxX+clearance,y:rect.midY),
                     CGPoint(x:rect.midX,y:rect.minY-clearance),CGPoint(x:rect.midX,y:rect.maxY+clearance)]
        let blocked = obstacles + [rect]
        let choices = edges.filter { bounds.contains($0) && place($0,within:bounds,diameter:diameter,avoiding:blocked) == $0 }
        return choices.min { hypot($0.x-p.x,$0.y-p.y) < hypot($1.x-p.x,$1.y-p.y) }
            ?? place(p,within:bounds,diameter:diameter,avoiding:blocked)
    }

    /// Find the first blocked section and steer around a reachable corner.
    /// The destination stays unchanged for the next route review.
    static func waypoint(from p:CGPoint,to goal:CGPoint,in bounds:CGRect,diameter:CGFloat,avoiding obstacles:[CGRect]) -> CGPoint {
        let r = max(44,diameter)/2 + 6
        let blocked = obstacles.map { $0.insetBy(dx:-r,dy:-r) }.filter { !$0.contains(p) }
        func entry(_ q:CGPoint,_ rect:CGRect) -> CGFloat? {
            var lo:CGFloat = 0, hi:CGFloat = 1
            for (start,delta,a,b) in [(p.x,q.x-p.x,rect.minX,rect.maxX),(p.y,q.y-p.y,rect.minY,rect.maxY)] {
                if abs(delta) < 0.001 {
                    if start < a || start > b { return nil }
                } else {
                    let u = (a-start)/delta, v = (b-start)/delta
                    lo = max(lo,min(u,v))
                    hi = min(hi,max(u,v))
                }
            }
            return lo <= hi ? lo : nil
        }
        var first:CGFloat = 2
        var wall = CGRect.null
        for rect in blocked {
            if let t = entry(goal,rect), t < first { wall = rect; first = t }
        }
        guard !wall.isNull else { return goal }
        var best = p
        var cost = CGFloat.infinity
        for x in [wall.minX-14,wall.maxX+14] {
            for y in [wall.minY-14,wall.maxY+14] {
                let q = CGPoint(x:x,y:y)
                guard bounds.contains(q) else { continue }
                let leg = hypot(q.x-p.x,q.y-p.y)
                guard leg > 6,!blocked.contains(where:{ entry(q,$0) != nil }) else { continue }
                let score = leg + hypot(q.x-goal.x,q.y-goal.y)
                if score < cost { cost = score; best = q }
            }
        }
        return best
    }
    static func bubble(center:CGPoint,size:CGSize,screen:CGRect,diameter:CGFloat) -> CGPoint {
        let above = center.y-diameter/2-12-size.height/2
        let below = center.y+diameter/2+12+size.height/2
        let proposed = above >= screen.minY+size.height/2 ? above : below
        let safe = CGRect(x:screen.minX+size.width/2,y:screen.minY+size.height/2,
                          width:max(0,screen.width-size.width),height:max(0,screen.height-size.height))
        return clamp(CGPoint(x:center.x,y:proposed),safe)
    }
}
