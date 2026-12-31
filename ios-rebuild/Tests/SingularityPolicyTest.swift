import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

@main enum SingularityPolicyTest {
    static func main() {
        precondition(SingularityPolicy.mood(listening:true,speaking:false,busy:false,working:false,sleeping:true,event:.idle) == .listening)
        precondition(SingularityPolicy.mood(listening:false,speaking:false,busy:true,working:true,sleeping:false,event:.idle) == .working)
        precondition(SingularityPolicy.mood(listening:false,speaking:false,busy:true,working:false,sleeping:false,event:.idle,research:true) == .researching)
        precondition(SingularityPolicy.mood(listening:false,speaking:false,busy:false,working:false,sleeping:false,event:.idle,approval:true) == .approval)
        precondition(SingularityPolicy.mood(listening:false,speaking:false,busy:false,working:false,sleeping:true,event:.idle,approval:true) == .sleeping)
        let area = CGRect(x:0,y:0,width:400,height:600)
        precondition(SingularityPolicy.keyboardEdge(CGRect(x:0,y:600,width:400,height:260),in:area) == .greatestFiniteMagnitude)
        precondition(SingularityPolicy.keyboardEdge(CGRect(x:0,y:440,width:400,height:260),in:area) == 440)
        precondition(SingularityPolicy.keyboardEdge(.zero,in:area) == .greatestFiniteMagnitude)
        let stage = CGRect(x:0,y:0,width:1024,height:768)
        let point = CGPoint(x:512,y:384)
        let panel = CGSize(width:242,height:102)
        let initialPanel = SingularityPolicy.bubble(center:point,size:panel,screen:stage,diameter:60)
        let field = CGRect(x:initialPanel.x-121,y:initialPanel.y-51,width:242,height:102)
        let shifted = SingularityPolicy.bubble(center:point,size:panel,screen:stage,diameter:60,avoid:field)
        precondition(initialPanel.x>point.x && shifted.x<point.x)
        for diameter:CGFloat in [30,48,80] {
            for x:CGFloat in [42,200,358] {
                for y:CGFloat in [48,300,552] {
                    let center = CGPoint(x:x,y:y)
                    let size = CGSize(width:292,height:124)
                    let anchor = SingularityPolicy.bubble(center:center,size:size,screen:area,diameter:diameter)
                    let card = CGRect(x:anchor.x-146,y:anchor.y-62,width:292,height:124)
                    let host = SingularityPolicy.CompanionLayout(center:center,diameter:diameter,message:card)
                    let local = CGRect(origin:.zero,size:host.frame.size)
                    guard let dialogue = host.dialogue else { preconditionFailure() }
                    precondition(local.contains(dialogue) && local.contains(host.body))
                    precondition(dialogue.offsetBy(dx:host.frame.minX,dy:host.frame.minY) == card)
                    let single = SingularityPolicy.CompanionLayout(center:center,diameter:diameter,message:nil)
                    precondition(single.dialogue == nil && single.frame.width == diameter)
                    precondition(host.body.offsetBy(dx:host.frame.minX,dy:host.frame.minY) == single.frame)
                    precondition(!dialogue.intersects(host.body))
                }
            }
        }
        let control = CGRect(x:150,y:240,width:100,height:60)
        let left = CGPoint(x:30,y:270), right = CGPoint(x:370,y:270)
        let around = SingularityPolicy.waypoint(from:left,to:right,in:area,diameter:48,avoiding:[control])
        precondition(around != left && around != right && area.contains(around))
        precondition(!control.insetBy(dx:-30,dy:-30).contains(around))
        let clear = SingularityPolicy.waypoint(from:left,to:right,in:area,diameter:48,avoiding:[])
        precondition(clear == right)
        let parked = SingularityPolicy.beside(control,from:left,in:area,diameter:48,avoiding:[])
        precondition(parked.x < control.minX-24 && parked.y == control.midY)
        let wall = CGRect(x:170,y:0,width:30,height:600)
        precondition(SingularityPolicy.waypoint(from:left,to:right,in:area,diameter:48,avoiding:[wall]) == left)
        let detour = SingularityPolicy.localLeg(from:left,toward:right,in:area,diameter:48,avoiding:[wall])
        precondition(detour != left && detour.x < wall.minX-30 && area.contains(detour))
        let narrow = CGRect(x:374,y:191,width:0,height:0)
        let fixed = CGPoint(x:narrow.minX,y:narrow.minY)
        precondition(SingularityPolicy.localLeg(from:fixed,toward:right,in:narrow,diameter:48,avoiding:[]) == fixed)
        let row = CGRect(x:0,y:230,width:440,height:64)
        let down = CGPoint(x:374,y:740)
        let pocket = CGRect(x:30,y:100,width:380,height:720)
        precondition(SingularityPolicy.waypoint(from:fixed,to:down,in:pocket,diameter:48,avoiding:[row]) == fixed)
        let leg = SingularityPolicy.localLeg(from:fixed,toward:down,in:pocket,diameter:48,avoiding:[row])
        precondition(leg != fixed && leg.y < row.minY-30)
        precondition(SingularityPolicy.localLeg(from:fixed,toward:down,in:pocket,diameter:48,avoiding:[pocket]) == fixed)
        let start = Date()
        for size in [CGSize(width:440,height:956),CGSize(width:956,height:440),CGSize(width:320,height:568)] {
            for d:CGFloat in [30,40,48,56,80] {
                let screen = CGRect(origin:.zero,size:size)
                let bounds = SingularityPolicy.bounds(screen,diameter:d,keyboard:size.height-120)
                let block = CGRect(x:bounds.minX,y:bounds.minY,width:60,height:60)
                for index in 0..<1000 {
                    let desired = CGPoint(x:index%300,y:index%500)
                    let result = SingularityPolicy.place(desired,within:bounds,diameter:d,avoiding:[block])
                    precondition(result.y + d/2 < size.height-120 && result.x >= d/2)
                    precondition(!block.contains(result))
                    let pos = SingularityPolicy.bubble(center:result,size:CGSize(width:280,height:100),screen:screen,diameter:d)
                    precondition(pos.x >= 140 && pos.x <= size.width-140 && pos.y >= 50 && pos.y <= size.height-50)
                }
            }
        }
        print("15,000 companion placements and behavior checks passed in \(Date().timeIntervalSince(start))s")
    }
}
