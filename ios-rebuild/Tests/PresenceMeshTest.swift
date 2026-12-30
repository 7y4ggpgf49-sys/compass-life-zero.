import Foundation
@main enum PresenceMeshTest {
    static func main() {
        let face = PresenceMesh.face
        for mesh in [face,PresenceMesh.smile,PresenceMesh.suit] {
            precondition(mesh.vertices.count == mesh.normals.count)
            precondition(mesh.indices.allSatisfy{$0 >= 0 && Int($0) < mesh.vertices.count})
            precondition(mesh.indices.count % 3 == 0)
            for n in mesh.normals { precondition(abs(n.x*n.x+n.y*n.y+n.z*n.z-1)<0.001) }
        }
        precondition(face.indices == PresenceMesh.smile.indices && face.vertices != PresenceMesh.smile.vertices)
        for p in FrameProfile.allCases {
            precondition(p.rate(maximum:120,low:true,custom:999)<=24)
            precondition(p.rate(maximum:60,low:false,custom:999)<=60)
        }
        var policy = MotionBudget()
        for _ in 0..<50 { policy.sample(0.1,rate:60) }
        precondition(policy.reduced)
        for _ in 0..<250 { policy.sample(1/60,rate:60) }
        precondition(!policy.reduced)
        print("PASS • original neutral and smile mesh topology, indices, normals, frame-rate bounds and load recovery")
    }
}
