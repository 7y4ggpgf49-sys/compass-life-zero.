import SwiftUI
import Metal

struct SingularityRenderer: View {
    let diameter:CGFloat
    let state:SingularityMood
    let amplitude:Double
    let moving:Bool
    let lowPower:Bool
    @AppStorage("gravity.disk") private var intensity = 0.82
    @AppStorage("gravity.density") private var density = 0.7
    @State private var clock = SingularityClock()
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    private static let metal:Bool = {
        guard !ProcessInfo.processInfo.arguments.contains("-CompassCanvasOnly"),
              let library = MTLCreateSystemDefaultDevice()?.makeDefaultLibrary() else { return false }
        return library.functionNames.contains("compassSingularity")
    }()
    private var profile:(rate:Double,energy:Double) {
        switch state {
        case .sleeping: return (0.16,0.02)
        case .idle: return (0.55,0.24)
        case .curiosity: return (0.83,0.51)
        case .greeting: return (1.12,0.74)
        case .listening: return (0.9,0.42)
        case .speaking: return (1.16,0.48)
        case .thinking: return (1.6,0.53)
        case .working: return (1.85,0.67)
        case .observing: return (0.48,0.34)
        case .following: return (1.02,0.45)
        case .warning: return (0.9,0.81)
        case .celebrating: return (1.95,0.95)
        }
    }
    private var rate:Double { moving && !reduce && phase == .active ? profile.rate : 0 }

    var body:some View {
        let speed = rate
        let signal = amplitude.isFinite ? min(1,max(0,amplitude)) : 0
        let energy = min(1,profile.energy + signal*0.66)
        TimelineView(.animation(minimumInterval:1.0/(lowPower ? 20.0 : (signal > 0.2 ? 120.0 : 60.0)),paused:speed == 0)) { _ in
            let t = clock.value(at:ProcessInfo.processInfo.systemUptime)
            SingularityFrame(t:t,energy:energy,ember:state == .warning ? 1 : 0,lowPower:lowPower,metal:Self.metal,density:density,diskGain:intensity*1.55)
                .animation(speed == 0 ? nil : .easeOut(duration:0.12),value:energy)
        }
        .frame(width:diameter,height:diameter)
        .clipped().allowsHitTesting(false)
        .onChange(of:speed,initial:true) { _,value in clock.set(rate:value,at:ProcessInfo.processInfo.systemUptime) }
        .onDisappear { clock.set(rate:0,at:ProcessInfo.processInfo.systemUptime) }
    }
}

private struct SingularityFrame:View, Animatable {
    let t:Double
    var energy:Double
    let ember:Double
    let lowPower,metal:Bool
    let density,diskGain:Double
    var animatableData:Double {
        get { energy }
        set { energy = newValue }
    }
    private var roll:Double { -0.32 + 0.23*sin(t*0.37) + 0.07*sin(t*0.93) }
    private var pitch:Double { 0.26 + 0.135*sin(t*0.63) + 0.045*energy }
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

struct SingularityBurst:View {
    let moving:Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.scenePhase) private var phase
    @State private var started = Date.now
    @State private var done = false
    var body:some View {
        let live = moving && !reduce
        ZStack {
            if live && !done {
                TimelineView(.animation(minimumInterval:1.0/60)) { tick in
                    let progress = min(1,max(0,tick.date.timeIntervalSince(started)/0.95))
                    Canvas { c,size in
                        let fade = pow(1-progress,1.6)
                        let w = max(1,Double(size.width)/2-40), h = max(1,Double(size.height)/2-40)
                        c.translateBy(x:size.width/2,y:size.height/2)
                        var motes = Path(),streaks = Path()
                        for seed in SingularityOrbits.seeds.prefix(30) {
                            let dx = cos(seed.phase),dy = sin(seed.phase)
                            let x = w*pow(abs(dx),0.38)*(dx < 0 ? -1 : 1)
                            let y = h*pow(abs(dy),0.38)*(dy < 0 ? -1 : 1)
                            let distance = (10+20*seed.brightness)*(1-fade)
                            let p = CGPoint(x:x+dx*distance,y:y+dy*distance+progress*progress*9)
                            let radius = (0.8+seed.brightness)*sqrt(fade)
                            motes.addEllipse(in:CGRect(x:p.x-radius,y:p.y-radius,width:2*radius,height:2*radius))
                            streaks.move(to:p)
                            streaks.addLine(to:CGPoint(x:p.x-dx*5*fade,y:p.y-dy*5*fade))
                        }
                        c.opacity = fade
                        c.stroke(streaks,with:.color(.orange),lineWidth:0.65)
                        c.fill(motes,with:.color(Color(red:1,green:0.85,blue:0.44)))
                    }
                }.padding(-40)
            }
        }
        .allowsHitTesting(false).accessibilityHidden(true)
        .task(id:live) {
            guard live else { return }
            started = Date.now; done = false
            do { try await Task.sleep(for:.seconds(1)); done = true } catch {}
        }
    }
}
