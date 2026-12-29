import Foundation
#if canImport(CoreGraphics)
import CoreGraphics
#endif

@main enum SingularityPolicyTest {
    static func main() {
        precondition(SingularityPolicy.mood(listening:true,speaking:false,busy:false,working:false,sleeping:true,event:.idle) == .listening)
        precondition(SingularityPolicy.mood(listening:false,speaking:false,busy:true,working:true,sleeping:false,event:.idle) == .working)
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
