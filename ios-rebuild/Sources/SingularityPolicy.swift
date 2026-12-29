import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

enum SingularityMood:String,CaseIterable {
    case curiosity, idle, greeting, listening, thinking, speaking, working, observing, celebrating, warning, sleeping, following
}

struct SingularityPolicy {
    static func mood(listening:Bool,speaking:Bool,busy:Bool,working:Bool,sleeping:Bool,event:SingularityMood) -> SingularityMood {
        if listening { return .listening }
        if speaking { return .speaking }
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
    static func bubble(center:CGPoint,size:CGSize,screen:CGRect,diameter:CGFloat) -> CGPoint {
        let above = center.y-diameter/2-12-size.height/2
        let below = center.y+diameter/2+12+size.height/2
        let proposed = above >= screen.minY+size.height/2 ? above : below
        let safe = CGRect(x:screen.minX+size.width/2,y:screen.minY+size.height/2,
                          width:max(0,screen.width-size.width),height:max(0,screen.height-size.height))
        return clamp(CGPoint(x:center.x,y:proposed),safe)
    }
}
