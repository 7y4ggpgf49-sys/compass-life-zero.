import Foundation

/// Original, right-handed mesh. +Y up, face toward +Z. Rows are anatomical
/// cross sections interpolated along a single shared neutral/smile topology.
struct PresenceMesh {
    typealias V = SIMD3<Float>
    let vertices:[V], normals:[V], indices:[Int32]
    static let face = head(smile:0)
    static let smile = head(smile:1)
    static func head(smile:Float) -> Self {
        loft([(-0.14,0.009,0.014,0.061),(-0.131,0.033,0.044,0.042),
              (-0.109,0.058,0.069,0.019),(-0.074,0.08,0.097,-0.001),
              (-0.027,0.094,0.109,-0.014),(0.016,0.096,0.113,-0.017),
              (0.067,0.095,0.11,-0.016),(0.108,0.077,0.088,-0.017),
              (0.135,0.041,0.053,-0.016),(0.144,0.002,0.003,-0.015)],sides:80,steps:9) { x,y in
            func bulb(_ dx:Float,_ dy:Float,_ width:Float,_ height:Float) -> Float {
                let u = (abs(x)-dx)/width, v = (y-dy)/height
                return exp(-u*u-v*v)
            }
            let nose = 0.019*bulb(0,-0.008,0.012,0.048)+0.024*bulb(0,-0.041,0.016,0.013)
            let orbital = 0.007*bulb(0.04,0.027,0.034,0.012)-0.009*bulb(0.038,0.002,0.024,0.014)
            let cheek = (0.008+smile*0.004)*bulb(0.053,-0.035+smile*0.006,0.023,0.023)
            return nose+orbital+cheek+0.007*bulb(0,-0.078,0.046,0.025)+0.005*bulb(0,-0.116,0.028,0.011)
        }
    }
    static let suit = loft([(-0.135,0.089,0.074,0),(-0.053,0.161,0.116,-0.012),
        (0.055,0.15,0.101,-0.005),(0.186,0.104,0.085,0),(0.294,0.128,0.097,0),
        (0.4,0.153,0.119,0.015),(0.49,0.171,0.094,0),(0.525,0.188,0.085,0),
        (0.557,0.136,0.078,0),(0.592,0.062,0.058,0)],sides:36,steps:4)
    static func loft(_ rings:[(Float,Float,Float,Float)],sides:Int,steps:Int,
                     sculpt:(Float,Float)->Float = {_,_ in 0}) -> Self {
        var points = [V](), tri = [Int32]()
        for row in 0...((rings.count-1)*steps) {
            let index = min(rings.count-2,row/steps), f = Float(row-index*steps)/Float(steps)
            let a = rings[index], b = rings[index+1]
            func blend(_ x:Float,_ y:Float) -> Float { x+(y-x)*f }
            let y = blend(a.0,b.0)
            for i in 0..<sides {
                let angle = Float(i)*2*Float.pi/Float(sides)
                let x = sin(angle)*blend(a.1,b.1), front = cos(angle)
                let z = blend(a.3,b.3)+front*blend(a.2,b.2)+max(0,front)*sculpt(x,y)
                points.append(V(x,y,z))
                if row > 0 {
                    let p = Int32((row-1)*sides+i),q = Int32((row-1)*sides+(i+1)%sides),s = Int32(sides)
                    tri += [p,q,p+s,p+s,q,q+s]
                }
            }
        }
        var normals = [V](repeating:.zero,count:points.count)
        for i in stride(from:0,to:tri.count,by:3) {
            let a = Int(tri[i]),b = Int(tri[i+1]),c = Int(tri[i+2])
            let u = points[b]-points[a],v = points[c]-points[a]
            let normal = V(u.y*v.z-u.z*v.y,u.z*v.x-u.x*v.z,u.x*v.y-u.y*v.x)
            normals[a] += normal;normals[b] += normal;normals[c] += normal
        }
        for i in normals.indices {
            let n = normals[i]
            normals[i] /= max(1e-12,sqrt(n.x*n.x+n.y*n.y+n.z*n.z))
        }
        return Self(vertices:points,normals:normals,indices:tri)
    }
}

enum FrameProfile:String,CaseIterable {
    case automatic = "Automatic Intelligence", quality = "Maximum Quality",cinema = "Cinematic",balanced = "Balanced"
    case fast = "Maximum Performance",battery = "Battery Saver",custom = "Custom"
    func rate(maximum:Int,low:Bool,custom:Int) -> Int {
        let target:Int
        switch self {
        case .fast,.quality:target = 120
        case .battery:target = 24
        case .custom:target = min(120,max(15,custom))
        default:target = 60
        }
        return min(maximum,low ? min(24,target) : target)
    }
}
struct MotionBudget {
    var interval = 1.0/60,stress = 0
    var reduced = false
    mutating func sample(_ delta:Double,rate:Int) {
        guard delta.isFinite,delta > 0,delta < 1 else { return }
        interval += (delta-interval)*0.08
        if interval > 1.5/Double(max(1,rate)) { stress = min(120,stress+4) }
        else { stress = max(0,stress-1) }
        if stress >= 40 { reduced = true }
        if stress == 0 { reduced = false }
    }
}
