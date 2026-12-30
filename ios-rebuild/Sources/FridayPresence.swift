import Foundation

enum FridayForm:String,CaseIterable {
    case ambient = "Ambient energy", miniature = "Miniature", floating = "Floating figure"
    case body = "Full body", portrait = "Portrait", immersive = "Fullscreen", environment = "Environmental", minimal = "Minimal"
    static func resolve(preferred:String,automatic:Bool,compact:Bool,conserve:Bool,engaged:Bool,travel:Bool) -> Self {
        let choice = Self(rawValue:preferred) ?? .miniature
        if conserve || choice == .minimal { return .minimal }
        if !automatic { return compact && choice == .immersive ? .portrait : choice }
        if engaged { return .portrait }
        if travel { return .body }
        return compact ? .miniature : .floating
    }
}
enum FridayEnergy:String,CaseIterable {
    case signature, input, reasoning, output, verified, approval, error
    var rgb:Int {
        switch self {
        case .signature: return 0xFFD27A
        case .input: return 0x65CFFF
        case .reasoning: return 0xB59AFF
        case .output: return 0xFFFFFF
        case .verified: return 0x66EAA0
        case .approval: return 0xFFAF41
        case .error: return 0xFF646D
        }
    }
    var key:String { "presence.color."+rawValue }
    static func forMood(_ mood:SingularityMood) -> Self {
        switch mood {
        case .listening,.working,.understanding,.organizing,.navigating: return .input
        case .researching,.thinking,.planning: return .reasoning
        case .speaking,.presenting: return .output
        case .celebrating: return .verified
        case .approval: return .approval
        case .warning,.recovering: return .error
        default: return .signature
        }
    }
}
struct FridaySignal {
    let mouth:Double
    let pulse:Double
    let shimmer:Double
    init(speaking:Bool,listening:Bool,amplitude:Double,frequency:Double) {
        let level = amplitude.isFinite && (listening || speaking) ? max(0,min(1,amplitude)) : 0
        mouth = speaking ? level : 0
        pulse = level
        shimmer = frequency.isFinite && speaking ? level*min(1,max(0,frequency)) : 0
    }
}
struct FridaySpark {
    let u,v,w:Double
    static let pool:[Self] = (0..<480).map { i in
        func phase(_ k:Double) -> Double { (Double(i+1)*k).truncatingRemainder(dividingBy:1) }
        return Self(u:phase(0.61803398875),v:phase(0.41421356),w:phase(0.75487766))
    }
}

/// Coordinates are in a 100-unit stage. Portrait and body use the same skeleton.
struct FridayPose {
    let time,travel,turn,expression,gesture:Double
    let mood:SingularityMood
    var stride:Double { sin(time*5)*travel }
    var breath:Double { sin(time*1.8)*0.48 }
    var resting:Bool { mood == .sleeping || mood == .quiet || mood == .waiting }
    var blink:Double {
        if mood == .sleeping { return 0 }
        let phase = (time+0.32*sin(time*0.72)).truncatingRemainder(dividingBy:4.6)
        return 1-max(0,1-abs(phase-3.9)/0.115)*min(1,expression*1.6)
    }
    var gaze:Double { min(1,max(-1,turn+sin(time*0.85)*0.14*expression)) }
    var lift:Double {
        switch mood {
        case .greeting: return 0.9+0.08*sin(time*6)
        case .speaking,.approval,.celebrating: return 0.55+0.2*sin(time*2.6)
        case .thinking,.researching: return 0.7
        default: return 0
        }
    }
    func hand(_ side:Double) -> CGPoint {
        let wave = side > 0 ? lift*gesture : 0
        return CGPoint(x:50+side*(17+9*wave)+stride*5*side,y:51-wave*33+breath)
    }
    func spark(_ point:FridaySpark,scatter:Double,turbulence:Double) -> CGPoint {
        let a = point.u*6.2831853
        let h = (point.v+time*(0.04+point.w*0.035)).truncatingRemainder(dividingBy:1)
        let y = 91-h*87
        let contour = y < 24 ? 10.5 : (y < 55 ? 10+4*cos((y-24)*0.2) : 6.5)
        let wave = sin(time*1.7+a+h*5)*turbulence
        let x = 50+cos(a)*contour+wave*3+stride*(y > 55 ? 4 : 0)
        let dest = 50+cos(a+time*0.36)*(17+27*point.w)
        return CGPoint(x:x+(dest-x)*scatter,y:y+wave*2)
    }
}
