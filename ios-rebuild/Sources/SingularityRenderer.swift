import SwiftUI
import Metal

struct SingularityRenderer: View {
    let diameter:CGFloat
    let state:SingularityMood
    let amplitude:Double
    let moving:Bool
    let lowPower:Bool
    var absorbing = false
    var body:some View {
        TunedSingularity(state:state,diameter:diameter,amplitude:amplitude,moving:moving,lowPower:lowPower,absorbing:absorbing)
    }
}

private struct TunedSingularity:View {
    let state:SingularityMood
    let diameter:CGFloat
    let amplitude:Double
    let moving,lowPower,absorbing:Bool
    @AppStorage private var tuning:Double
    init(state:SingularityMood,diameter:CGFloat,amplitude:Double,moving:Bool,lowPower:Bool,absorbing:Bool) {
        self.state = state
        self.diameter = diameter
        self.amplitude = amplitude
        self.moving = moving
        self.lowPower = lowPower
        self.absorbing = absorbing
        _tuning = AppStorage(wrappedValue:1.0,"gravity.state."+state.rawValue)
    }
    private var gain:Double { tuning.isFinite ? min(1.5,max(0.5,tuning)) : 1 }
    @AppStorage("gravity.disk") private var intensity = 0.82
    @AppStorage("gravity.density") private var density = 0.7
    @StateObject private var clock = FridayDisplay()
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    private static let metal = FridayGravity.supported
    private var profile:(rate:Double,energy:Double) {
        switch state {
        case .sleeping: return (0.16,0.02)
        case .idle: return (1.0,0.24)
        case .curiosity: return (0.83,0.51)
        case .greeting: return (1.12,0.74)
        case .listening: return (0.9,0.42)
        case .speaking: return (1.16,0.48)
        case .thinking: return (1.6,0.53)
        case .researching: return (1.38,0.78)
        case .approval: return (0.37,0.71)
        case .recovering: return (0.64,0.58)
        case .working: return (1.85,0.67)
        case .observing: return (0.48,0.34)
        case .following: return (1.02,0.45)
        case .warning: return (0.9,0.81)
        case .celebrating: return (1.95,0.95)
        }
    }
    private var rate:Double { moving && !reduce && phase == .active ? profile.rate * gain * (absorbing ? 2.65 : 1) : 0 }

    var body:some View {
        let speed = rate
        let signal = amplitude.isFinite ? min(1,max(0,amplitude)) : 0
        let energy = min(1,profile.energy + signal*0.66)
        SingularityFrame(t:clock.angleTime,energy:energy,ember:state == .warning ? 1 : state == .recovering ? 0.75 : state == .approval ? 0.35 : 0,
                         lowPower:lowPower || clock.economical,metal:Self.metal,density:min(1,density*gain*(0.6+profile.energy*0.7)),diskGain:intensity*gain*(absorbing ? 2.8 : 1.55))
            .frame(width:diameter,height:diameter)
            .clipped().allowsHitTesting(false)
            .onAppear { clock.configure(rate:speed,lowPower:lowPower) }
            .onChange(of:speed) { _,value in clock.configure(rate:value,lowPower:lowPower) }
            .onChange(of:lowPower) { _,value in clock.configure(rate:speed,lowPower:value) }
            .onDisappear { clock.stop() }
    }
}

private struct SingularityFrame:View {
    let t:Double
    var energy:Double
    let ember:Double
    let lowPower,metal:Bool
    let density,diskGain:Double
    private var roll:Double { -0.32 + 0.93*t + 0.16*sin(t*0.91) }
    private var pitch:Double { 0.32 + 0.18*sin(t*1.23) + 0.045*energy }
    private var pulse:Double { 0.936 + 0.048*energy + 0.014*sin(t*1.6) }
    var body:some View {
        ZStack {
            if metal {
                Rectangle().fill(.white)
                    .colorEffect(ShaderLibrary.default.compassSingularity(
                        .boundingRect,.float(Float(t)),.float(Float(energy)),.float(Float(roll)),
                        .float(Float(pitch)),.float(Float(ember)),.float(Float(pulse)),.float(lowPower ? 0 : 1),.float(Float(diskGain))))
            }
            Canvas { context,size in
                let radius = Double(min(size.width,size.height))*0.5*pulse
                guard radius > 0 else { return }
                context.translateBy(x:size.width/2,y:size.height/2)
                context.rotate(by:.radians(roll))
                context.scaleBy(x:radius,y:radius)
                if !metal { fallback(&context) }
                particles(&context,radius:radius)
            }
        }
    }

    private func fallback(_ c:inout GraphicsContext) {
        let gold = Color(red:1,green:0.68-0.3*ember,blue:0.18)
        let ivory = Color(red:1,green:0.93-0.3*ember,blue:0.63)
        let disk = CGRect(x:-1,y:-1,width:2,height:2)
        c.fill(Path(ellipseIn:disk),with:.radialGradient(Gradient(colors:[.black,gold.opacity(0.22),.clear]),center:.zero,startRadius:0.30,endRadius:1))
        let n = lowPower ? 5 : 10
        c.opacity = min(1,diskGain)
        for k in 0..<n {
            var ribbon = Path()
            let f = Double(k)/Double(n)
            let a = 0.49+f*0.45
            for i in 0...48 {
                let u = Double(i)*Double.pi/24
                let x = a*cos(u)
                let bend = exp(-5.8*x*x)
                let h = sin(u) < 0 ? 0.42+0.20*f : 0.38+0.085*f
                let y = sin(u)*(a*sin(pitch)*(1-bend)+h*bend)
                let p = CGPoint(x:x,y:y+0.009*sin(u*7+t+f*4))
                if i == 0 { ribbon.move(to:p) } else { ribbon.addLine(to:p) }
            }
            let fade = 1-f
            c.stroke(ribbon,with:.color(gold.opacity(0.22*fade)),lineWidth:0.12)
            c.stroke(ribbon,with:.linearGradient(Gradient(colors:[ivory.opacity(fade),gold.opacity(fade),gold.opacity(0.14)]),startPoint:CGPoint(x:-0.72,y:0),endPoint:CGPoint(x:0.8,y:0)),lineWidth:0.019+0.009*sin(t+f*5))
        }
        c.opacity = 1
        let hole = Path(ellipseIn:CGRect(x:-0.356,y:-0.356,width:0.712,height:0.712))
        c.fill(hole,with:.color(.black))
        c.stroke(hole,with:.color(gold.opacity(0.45)),lineWidth:0.069)
        c.stroke(hole,with:.color(ivory),lineWidth:0.022)
    }

    private func particles(_ c:inout GraphicsContext,radius:Double) {
        let count = Int(Double(SingularityOrbits.budget(diameter:radius*2,lowPower:lowPower)) * min(1,max(0,density)))
        let trail = 0.036+energy*0.12
        let gold = Color(red:1,green:0.74-ember*0.34,blue:0.25)
        var small = Path(), bright = Path(), tail = Path(), tip = Path()
        for seed in SingularityOrbits.seeds.prefix(count) {
            let orbit = SingularityOrbits.Orbit(seed,time:t,pitch:pitch,energy:energy)
            let head = orbit.point()
            guard head.distanceSquared > 0.14 else { continue }
            let p = CGPoint(x:head.x,y:head.y)
            let r = (0.29+seed.brightness*0.43+energy*0.15)/radius
            let rect = CGRect(x:head.x-r,y:head.y-r,width:2*r,height:2*r)
            if head.depth > 0 && seed.brightness > 0.36 { bright.addEllipse(in:rect) }
            else { small.addEllipse(in:rect) }
            guard !lowPower || seed.brightness > 0.45 else { continue }
            let mid = orbit.point(trail*0.4), end = orbit.point(trail)
            guard mid.distanceSquared > 0.144 && end.distanceSquared > 0.144 else { continue }
            let m = CGPoint(x:mid.x,y:mid.y)
            tip.move(to:p); tip.addLine(to:m)
            tail.move(to:m); tail.addLine(to:CGPoint(x:end.x,y:end.y))
        }
        c.blendMode = .plusLighter
        c.stroke(tail,with:.color(gold.opacity(0.18)),lineWidth:0.46/radius)
        c.stroke(tip,with:.color(gold.opacity(0.49)),lineWidth:0.68/radius)
        c.fill(small,with:.color(gold.opacity(0.68)))
        c.stroke(bright,with:.color(gold.opacity(0.20)),lineWidth:1.25/radius)
        c.fill(bright,with:.color(Color(red:1,green:0.93,blue:0.72)))
    }
}
