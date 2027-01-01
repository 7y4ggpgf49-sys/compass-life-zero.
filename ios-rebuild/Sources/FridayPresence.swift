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

/// The eye targets lead the slower head turn. Only measured speech levels
/// affect the jaw. Damping uses seconds so the response matches across displays.
struct FridayExpression {
    private(set) var gaze = SIMD2<Double>.zero
    private(set) var brow = 0.0
    private(set) var nod = 0.0
    private(set) var jaw = 0.0
    mutating func update(pose:FridayPose,signal:FridaySignal,elapsed:Double,snap:Bool) {
        let dt = min(0.1,max(0,elapsed))
        let eye = snap ? 1 : 1-exp(-dt*26)
        let ease = snap ? 1 : 1-exp(-dt*7)
        let t = pose.time
        let facing = pose.mood == .listening || pose.mood == .speaking
        let thinking = pose.mood == .thinking || pose.mood == .researching || pose.mood == .planning
        let caution = pose.mood == .warning || pose.mood == .recovering
        let scale = min(1,max(0,pose.expression))
        let glance = tanh(4*sin(t*1.18+sin(t*0.7)))
        let horizontal = (facing ? 0.035 : 0.21)*glance + (thinking ? 0.28 : 0)
        let vertical = (thinking ? 0.33 : caution ? -0.25 : 0.0)+0.06*sin(t*1.71)
        let target = SIMD2<Double>(min(1,max(-1,pose.gaze+horizontal*scale)),vertical*scale)
        gaze += (target-gaze)*eye
        let raise = caution ? -0.67 : pose.mood == .approval ? 0.85 : facing ? 0.5 : thinking ? 0.22 : 0
        brow += (raise*scale-brow)*ease
        let pitch = pose.mood == .listening ? -0.07 : caution ? 0.05 : thinking ? -0.04 : 0
        nod += (pitch*scale-nod)*ease
        if pose.mood == .speaking && signal.mouth > 0 {
            jaw += (signal.mouth-jaw)*(snap ? 1 : 1-exp(-dt*40))
        } else { jaw = 0 }
    }
}

/// Integrate gait phase from actual travel speed, holding at rest. Projection
/// travel is airborne, so there is no implied contact with a physical floor.
struct ProjectionPose {
    /// Absolute morphs share a unit budget with the neutral face. Preserve
    /// eyelid closure before distributing the remaining articulation.
    static func weights(blink:Double,jaw:Double,smile:Double,brow:Double,shimmer:Double) -> [Double] {
        func clamp(_ v:Double) -> Double { v.isFinite ? min(1,max(0,v)) : 0 }
        let lid = clamp(blink)
        let others = [clamp(jaw)*0.56,clamp(smile),clamp(brow),clamp(-brow),clamp(shimmer)*0.24]
        let scale = min(1,(1-lid)/max(1e-9,others.reduce(0,+)))
        return [lid]+others.map { $0*scale }
    }

    private(set) var stride = 0.0
    private(set) var seat = 0.0
    private(set) var lean = 0.0
    private var angle = 0.0,stillTime = 0.0
    mutating func advance(_ seconds:Double,speed:Double,waiting:Bool,active:Bool) {
        guard active else { self = Self();return }
        let dt = min(0.08,max(0,seconds.isFinite ? seconds : 0))
        let movement = min(1,max(0,speed.isFinite ? speed : 0))
        stillTime = waiting && movement < 0.025 ? min(4,stillTime+dt) : 0
        let rest = stillTime >= 2.5 ? 1.0 : 0.0
        seat += (rest-seat)*(1-exp(-dt*3.4))
        lean += (seat-lean)*(1-exp(-dt*6))
        angle = (angle+dt*6.2*sqrt(movement)).truncatingRemainder(dividingBy:2*Double.pi)
        stride += (sin(angle)*movement*(1-seat)-stride)*(1-exp(-dt*14))
    }
}

/// Preserve the same six core paths at every quality level. Only the outer
/// strands and secondary effects fade out under load.
struct FridayRibbonBudget {
    private(set) var detail = 1.0
    mutating func update(interval:Double,reduced:Bool) {
        guard interval.isFinite,interval>0 else { return }
        let amount = min(interval,0.05)
        detail = reduced ? max(0,detail-amount*3) : min(1,detail+amount*1.5)
    }
    static func sampleStep(diameter:Double) -> Int {
        diameter > 110 ? 1 : diameter > 64 ? 2 : 3
    }
    static func stroke(radius:Double) -> Double {
        min(1.25,max(0.48,radius*0.004))
    }
    static func weight(index:Int,detail:Double) -> Double {
        index < 6 ? 1 : min(1,max(0,detail*3-Double(index%3)))
    }
}

enum FridayPresenceController:String {
    case standby, message, listening = "Listening", speaking = "Speaking", reasoning = "Thinking"
    static func select(active:Bool,occupied:Bool,message:Bool,listening:Bool,speaking:Bool,thinking:Bool) -> Self {
        guard active && !occupied else { return .standby }
        if listening { return .listening }
        if message { return .message }
        if speaking { return .speaking }
        return thinking ? .reasoning : .standby
    }
}

/// The stage receives only the space left after navigation, safe areas and
/// the native reply row. Reserve a real panel region instead of obscuring
/// the projection or placing gesture recognizers over scrollable content.
struct FridayStageFraming {
    let sideways:Bool
    let diameter, panelWidth, panelHeight, gap:CGFloat

    init(size:CGSize, panel:Bool, presentation:Bool, largeText:Bool) {
        let w = size.width.isFinite ? max(0,size.width) : 0
        let h = size.height.isFinite ? max(0,size.height) : 0
        sideways = panel && w >= 490 && w > h*1.18
        gap = panel ? min(12,(sideways ? w : h)*0.04) : 0
        if sideways {
            let room = w-gap
            panelWidth = max(room*(largeText ? 0.66 : 0.55),room-h)
            panelHeight = h
            diameter = max(0,min(h,room-panelWidth))
        } else {
            let room = h-gap
            let fraction:CGFloat = largeText ? 0.69 : (presentation ? 0.58 : 0.37)
            panelWidth = panel ? w : 0
            panelHeight = panel ? room*fraction : 0
            diameter = max(0,min(w,room-panelHeight))
        }
    }
}
