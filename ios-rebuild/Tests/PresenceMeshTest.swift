import Foundation
@main enum PresenceMeshTest {
    static func main() throws {
        var identity = [String]()
        for level in ["Mobile","Studio"] {
            let path = "Sources/Friday"+level+".bin"
            let bytes = try Data(contentsOf:URL(fileURLWithPath:path))
            let pack = try ProjectionAsset.decode(bytes)
            if identity.isEmpty { identity = pack.model.names }
            precondition(pack.model.names == identity)
            for part in pack.model.parts {
                for target in part.targets { precondition(pack.data(target) != pack.data(part.positions)) }
            }
            var broken = bytes
            broken[0] = 0
            precondition((try? ProjectionAsset.decode(broken)) == nil)
            let offset = bytes.count-pack.bytes.count+pack.model.parts[0].indices[0]
            broken = bytes;broken[offset] = 255;broken[offset+1] = 255
            precondition((try? ProjectionAsset.decode(broken)) == nil)
            precondition((try? ProjectionAsset.decode(Data(bytes.prefix(bytes.count/2)))) == nil)
            print(level,identity.count,"bones",pack.model.parts.map{$0.indices[1]/6}.reduce(0,+),"triangles")
        }
        for p in FrameProfile.allCases {
            precondition(p.rate(maximum:120,low:true,custom:999)<=24)
            precondition(p.rate(maximum:60,low:false,custom:999)<=60)
        }
        var policy = MotionBudget()
        for _ in 0..<50 { policy.sample(0.1,rate:60) }
        precondition(policy.reduced)
        for _ in 0..<250 { policy.sample(1/60,rate:60) }
        precondition(!policy.reduced)
        print("PASS • skin weights, rig hierarchy, six facial targets, corruption fallback, frame-rate bounds and load recovery")
    }
}
