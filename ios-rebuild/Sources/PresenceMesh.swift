import Foundation

/// Fixed local assets. No downloaded models, embedded code or external resources.
struct ProjectionAsset:Decodable,Sendable {
    struct Surface:Decodable,Sendable {
        let name:String
        let count:Int
        let positions,normals,uv,indices,bones,weights,texture:[Int]
        let targets:[[Int]]
    }
    let names:[String],parents:[Int],pivots:[[Float]],parts:[Surface]
    enum Failure:Error { case damaged }
    struct Package:Sendable {
        let model:ProjectionAsset
        let bytes:Data
        func data(_ range:[Int]) -> Data { bytes.subdata(in:range[0]..<(range[0]+range[1])) }
    }
    static func decode(_ input:Data) throws -> Package {
        guard input.count>8,input.count<20_000_000,input.prefix(4)==Data("FRY1".utf8) else { throw Failure.damaged }
        let offset = Int(input.withUnsafeBytes { $0.loadUnaligned(fromByteOffset:4,as:UInt32.self) })+8
        guard offset < input.count,offset < 131072 else { throw Failure.damaged }
        let model = try JSONDecoder().decode(Self.self,from:input.subdata(in:8..<offset))
        let pack = Package(model:model,bytes:input.subdata(in:offset..<input.count))
        try model.check(pack)
        return pack
    }
    private func check(_ pack:Package) throws {
        guard names.count == 74,Set(names).count == names.count,parents.count == names.count,
              pivots.count == names.count,parents.first == -1,names.first == "root",names.contains("head"),
              parts.map(\.name) == ["suit","skin","eyes","hair"] || parts.map(\.name) == ["suit","skin","eyes","hair","filaments"]
        else { throw Failure.damaged }
        for i in names.indices {
            guard (i == 0 || (0..<i).contains(parents[i])),pivots[i].count == 3,
                  pivots[i].allSatisfy({$0.isFinite && abs($0)<12}) else { throw Failure.damaged }
        }
        func range(_ r:[Int],_ length:Int? = nil) throws {
            guard r.count==2,r[0]>=0,r[1]>=0,r[1]<=pack.bytes.count,r[0]<=pack.bytes.count-r[1],
                  r[0]%4==0,length == nil || length == r[1] else { throw Failure.damaged }
        }
        for part in parts {
            let n = part.count
            guard (1...65535).contains(n),part.targets.count == (part.name == "skin" ? 6 : 0) else { throw Failure.damaged }
            for r in [part.positions,part.normals]+part.targets { try range(r,n*12) }
            try range(part.indices);try range(part.bones,n*8);try range(part.weights,n*16)
            try range(part.uv,n*8);try range(part.texture)
            guard part.indices[1]>0,part.indices[1]%6==0,part.indices[1]<=n*24 else { throw Failure.damaged }
            try pack.bytes.withUnsafeBytes { (raw:UnsafeRawBufferPointer) in
                for (r,limit) in [(part.indices,n),(part.bones,names.count)] {
                    for i in stride(from:r[0],to:r[0]+r[1],by:2) {
                        if Int(raw.loadUnaligned(fromByteOffset:i,as:UInt16.self))>=limit { throw Failure.damaged }
                    }
                }
                for r in [part.positions,part.normals,part.uv]+part.targets {
                    for i in stride(from:r[0],to:r[0]+r[1],by:4) {
                        let x = raw.loadUnaligned(fromByteOffset:i,as:Float.self)
                        guard x.isFinite,abs(x)<20 else { throw Failure.damaged }
                    }
                }
                for i in 0..<n {
                    var sum:Float = 0
                    for j in 0..<4 {
                        let x = raw.loadUnaligned(fromByteOffset:part.weights[0]+i*16+j*4,as:Float.self)
                        guard (0...1).contains(x) else { throw Failure.damaged }
                        sum += x
                    }
                    guard abs(sum-1)<0.001 else { throw Failure.damaged }
                }
            }
        }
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
        guard delta.isFinite,delta > 0 else { return }
        interval += (min(0.25,delta)-interval)*0.08
        if interval > 1.5/Double(max(1,rate)) { stress = min(120,stress+4) }
        else { stress = max(0,stress-1) }
        if stress >= 40 { reduced = true }
        if stress == 0 { reduced = false }
    }
}
