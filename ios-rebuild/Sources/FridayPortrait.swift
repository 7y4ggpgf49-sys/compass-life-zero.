import SwiftUI

extension FridayEnergy {
    func color(_ value:Int) -> Color {
        Color(red:Double(value >> 16 & 255)/255,green:Double(value >> 8 & 255)/255,blue:Double(value & 255)/255)
    }
}

struct FridayPortrait:View {
    let diameter:CGFloat
    let state:SingularityMood
    let amplitude,frequency:Double
    let moving,lowPower,dispersing:Bool
    let velocity:CGPoint
    let stage:Bool
    @StateObject private var clock = FridayDisplay()
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityVoiceOverEnabled) private var reader
    @AppStorage("presence.form") private var preferred = FridayForm.miniature.rawValue
    @AppStorage("presence.automatic") private var automatic = true
    @AppStorage("presence.still") private var still = false
    @AppStorage("presence.detail") private var detail = 2
    @AppStorage("presence.opacity") private var opacity = 1.0
    @AppStorage("presence.gesture") private var gesture = 0.85
    @AppStorage("presence.expression") private var expression = 0.85
    @AppStorage("presence.turbulence") private var turbulence = 0.7
    @AppStorage("presence.point") private var point = 1.0
    @AppStorage("presence.quality") private var quality = 1
    @AppStorage("gravity.distort") private var ambient = true
    @AppStorage("gravity.strength") private var light = 0.8
    @AppStorage("gravity.disk") private var brightness = 0.82
    @AppStorage("gravity.density") private var density = 0.7
    @State private var pressure = false
    @State private var constrained = FridayLivingLayer.conserve
    @AppStorage("compass.motion") private var motion = true
    @State private var formed = false
    private var stillImage:Bool { !moving || !motion || reduce || reader || still || phase != .active || state == .sleeping }
    private var conserve:Bool { lowPower || pressure || constrained || quality == 0 }
    private var speed:Double { min(1,hypot(velocity.x,velocity.y)/95) }
    private var form:FridayForm {
        .resolve(preferred:preferred,automatic:automatic,compact:!stage,conserve:pressure,
                 engaged:[.speaking,.listening,.approval].contains(state),travel:speed > 0.32)
    }
    private var active:Bool { !stillImage && form != .minimal }
    var body:some View {
        let appearance = form
        let quiet = conserve || clock.economical
        let audio = FridaySignal(speaking:state == .speaking,listening:state == .listening,
                                 amplitude:stillImage ? 0 : amplitude,frequency:frequency)
        let pose = FridayPose(time:active ? clock.angleTime : 0,travel:active ? speed : 0,
                              turn:active ? velocity.x/100 : 0,expression:expression,gesture:gesture,mood:state)
        let free = appearance == .ambient || appearance == .environment
        let full = appearance == .body || appearance == .immersive
        let count = min(480,max(0,Int(min(1,max(0,density)) * (quiet ? 42 : (diameter < 96 ? 115 : 480)))))
        let zoom = full ? 1.0 : (appearance == .floating ? 1.52 : (appearance == .portrait ? 3.45 : 2.68))
        let scatter = free || (active && (!formed || dispersing)) ? 1.0 : 0.0
        let energy = FridayEnergy.forMood(state)
        ZStack(alignment:.bottomTrailing) {
            if appearance == .minimal {
                Image(systemName:"person.wave.2.fill").resizable().scaledToFit().padding(diameter*0.18)
                    .background(.regularMaterial,in:Circle())
            } else {
                EnergyCanvas(energy:energy,pose:pose,signal:audio,zoom:zoom,scatter:scatter,
                             count:count,point:point,turbulence:turbulence,detail:quiet ? min(detail,1) : detail,
                             illumination:ambient && !quiet ? light : 0,brightness:brightness,
                             diffuse:appearance == .environment)
                    .id(energy)
                    .transition(.opacity)
                    .animation(active ? .easeInOut(duration:0.62) : nil,value:zoom)
                    .animation(active ? .easeInOut(duration:0.48) : nil,value:scatter)
                    .opacity(min(1,max(0.4,opacity)))
            }
            if state != .idle {
                Image(systemName:state.presenceSymbol).font(.system(size:min(18,diameter*0.22),weight:.semibold))
                    .padding(3).background(.regularMaterial,in:Circle())
            }
        }
        .animation(active ? .easeInOut(duration:0.22) : nil,value:energy)
        .frame(width:diameter,height:diameter)
        .onChange(of:active,initial:true) { _,run in
            clock.configure(rate:run ? 1 : 0,lowPower:conserve)
            formed = true
        }
        .onChange(of:conserve) { _,low in clock.configure(rate:active ? 1 : 0,lowPower:low) }
        .onReceive(NotificationCenter.default.publisher(for:ProcessInfo.thermalStateDidChangeNotification)) { _ in
            constrained = FridayLivingLayer.conserve
        }
        .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in
            constrained = FridayLivingLayer.conserve
        }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)) { _ in pressure = true }
        .onDisappear { clock.stop() }
        .onAppear { clock.configure(rate:active ? 1 : 0,lowPower:conserve) }
        .allowsHitTesting(false)
    }
}

extension SingularityMood {
    var presenceSymbol:String {
        switch self {
        case .understanding: return "text.magnifyingglass"
        case .planning: return "calendar"
        case .navigating: return "location.fill"
        case .organizing: return "list.bullet"
        case .presenting: return "text.bubble"
        case .waiting: return "hourglass"
        case .quiet: return "bell.slash"
        case .offline: return "wifi.slash"
        case .listening: return "mic.fill"
        case .speaking: return "waveform"
        case .greeting: return "hand.wave.fill"
        case .celebrating: return "checkmark"
        case .researching: return "magnifyingglass"
        case .working: return "gearshape.fill"
        case .thinking: return "ellipsis"
        case .approval: return "hand.raised.fill"
        case .recovering,.warning: return "exclamationmark.triangle.fill"
        case .sleeping: return "moon.fill"
        case .following: return "location.fill"
        default: return "eye"
        }
    }
}

private struct EnergyCanvas:View,Animatable {
    let energy:FridayEnergy
    let pose:FridayPose
    let signal:FridaySignal
    var zoom,scatter:Double
    let count:Int
    let point,turbulence:Double
    let detail:Int
    let illumination,brightness:Double
    let diffuse:Bool
    @AppStorage private var rgb:Int
    @AppStorage private var gain:Double
    nonisolated var animatableData:AnimatablePair<Double,Double> {
        get { .init(zoom,scatter) }
        set { zoom = newValue.first; scatter = newValue.second }
    }
    init(energy:FridayEnergy,pose:FridayPose,signal:FridaySignal,zoom:Double,scatter:Double,count:Int,
         point:Double,turbulence:Double,detail:Int,illumination:Double,brightness:Double,diffuse:Bool) {
        self.energy = energy; self.pose = pose; self.signal = signal; self.zoom = zoom; self.scatter = scatter
        self.count = count; self.point = point; self.turbulence = turbulence; self.detail = detail
        self.illumination = illumination; self.brightness = brightness; self.diffuse = diffuse
        _rgb = AppStorage(wrappedValue:energy.rgb,energy.key)
        _gain = AppStorage(wrappedValue:1.0,"gravity.state."+pose.mood.rawValue)
    }
    var body:some View {
        let tint = energy.color(rgb)
        let intensity = min(1.5,max(0.5,gain))
        Canvas(rendersAsynchronously:true) { ctx,size in
            let scale = size.width/100
            ctx.scaleBy(x:scale,y:scale)
            let focus = CGPoint(x:50,y:42)
            let field = Gradient(colors:[tint.opacity((0.3+0.18*signal.pulse)*intensity),.clear])
            ctx.fill(Path(CGRect(x:0,y:0,width:100,height:100)),with:.radialGradient(field,center:focus,startRadius:0,endRadius:48))
            if illumination > 0 {
                var threads = Path()
                for i in 0..<7 {
                    let a = Double(i)*0.85+pose.time*0.36
                    let y = 48+sin(a)*20
                    threads.move(to:CGPoint(x:6,y:y))
                    threads.addCurve(to:CGPoint(x:94,y:100-y),control1:CGPoint(x:32,y:y-40),control2:CGPoint(x:64,y:116-y))
                }
                ctx.stroke(threads,with:.color(tint.opacity(illumination*0.24)),lineWidth:0.35+signal.pulse)
            }
            var figure = ctx
            figure.translateBy(x:50,y:4)
            figure.scaleBy(x:zoom,y:zoom)
            figure.translateBy(x:-50,y:-3)
            figure.opacity = (1-scatter)*(0.62+0.38*brightness)
            anatomy(&figure,tint)
            var dots = Path(), trails = Path()
            for p in FridaySpark.pool.prefix(max(scatter > 0 ? 40 : 0,count)) {
                let raw = pose.spark(p,scatter:scatter,turbulence:turbulence)
                let factor = zoom+(1-zoom)*scatter
                let x = 50+(raw.x-50)*factor
                let y = 4+(raw.y-3)*factor
                guard y < 99 else { continue }
                let r = point*(0.28+p.w*0.62+signal.shimmer*0.55)
                dots.addEllipse(in:CGRect(x:x-r,y:y-r,width:r*2,height:r*2))
                if p.w > 0.8 {
                    trails.move(to:CGPoint(x:x,y:y))
                    trails.addLine(to:CGPoint(x:x-pose.gaze*4,y:y+(diffuse ? 11 : 3)))
                }
            }
            ctx.stroke(trails,with:.color(tint.opacity(0.4)),lineWidth:0.44)
            ctx.fill(dots,with:.color(tint.opacity(0.5+0.45*brightness)))
        }
    }
    private func anatomy(_ ctx:inout GraphicsContext,_ tint:Color) {
        let ink = Color(red:0.045,green:0.065,blue:0.14)
        let rim = GraphicsContext.Shading.color(tint)
        let body = Gradient(colors:[tint.opacity(0.87),ink.opacity(0.94),tint.opacity(0.62)])
        let b = pose.breath
        func pt(_ x:Double,_ y:Double) -> CGPoint { CGPoint(x:x,y:y) }
        func stroke(_ path:Path,_ width:Double,_ color:Color) {
            ctx.stroke(path,with:.color(color),style:StrokeStyle(lineWidth:width,lineCap:.round,lineJoin:.round))
        }
        for side in [-1.0,1.0] {
            let s = side
            var leg = Path()
            leg.move(to:pt(50+s*4,52))
            let knee = pt(50+s*5+s*pose.stride*6+(pose.resting ? 10 : 0),pose.resting ? 58 : 72)
            leg.addLine(to:knee)
            leg.addLine(to:pt(knee.x+s*pose.stride*3,pose.resting ? 77 : 93))
            leg.addRelativeArc(center:pt(knee.x+s*pose.stride*3,pose.resting ? 77 : 93),radius:2,startAngle:.degrees(90),delta:.degrees(-70))
            stroke(leg,6,tint); stroke(leg,4.6,ink)
            let hand = pose.hand(s)
            var arm = Path()
            arm.move(to:pt(50+s*9,28+b))
            arm.addQuadCurve(to:hand,control:pt(50+s*16,43+b))
            stroke(arm,4,tint); stroke(arm,2.8,ink)
            for n in -2...2 {
                var finger = Path()
                finger.move(to:hand)
                let sign = hand.y < 35 ? -1.0 : 1.0
                finger.addLine(to:pt(hand.x+Double(n)*0.94,hand.y+sign*(4-abs(Double(n))*0.55)))
                stroke(finger,0.68,tint)
            }
        }
        ctx.translateBy(x:0,y:b)
        var torso = Path()
        torso.move(to:pt(47,19)); torso.addQuadCurve(to:pt(39,27),control:pt(48,25))
        torso.addCurve(to:pt(41,54),control1:pt(37,34),control2:pt(48,42))
        torso.addQuadCurve(to:pt(59,54),control:pt(50,58))
        torso.addCurve(to:pt(61,27),control1:pt(52,42),control2:pt(63,34))
        torso.addQuadCurve(to:pt(53,19),control:pt(52,25))
        torso.closeSubpath()
        ctx.fill(torso,with:.linearGradient(body,startPoint:pt(38,32),endPoint:pt(61,30)))
        stroke(torso,0.55,tint)
        for s in [-1.0,1.0] {
            var network = Path()
            network.move(to:pt(50+s*10,28))
            network.addLine(to:pt(50,33))
            network.addLine(to:pt(50+s*7,39))
            network.addLine(to:pt(50,46))
            stroke(network,0.32,tint)
        }
        ctx.translateBy(x:50+pose.gaze*0.65,y:14)
        ctx.rotate(by:.degrees(pose.gaze*7+(pose.resting ? 9 : 0)))
        let hair = Path(ellipseIn:CGRect(x:-9,y:-10,width:18,height:22))
        ctx.fill(hair,with:.color(ink))
        stroke(hair,0.65,tint)
        for i in 0..<(detail == 0 ? 6 : 18) {
            let s = i%2 == 0 ? -1.0 : 1.0
            let n = Double(i)/18
            let flow = sin(pose.time*1.3+n*3)*turbulence
            var lock = Path()
            lock.move(to:pt(1,-9))
            lock.addCurve(to:pt(s*(8+6*n)+flow*3,15+n*8),control1:pt(s*15,-10),control2:pt(s*(6+n*8)+flow,10))
            stroke(lock,0.22+0.38*n,tint.opacity(0.4+0.5*n))
        }
        var mask = Path()
        mask.move(to:pt(2,-7.8))
        mask.addQuadCurve(to:pt(7,-2),control:pt(4,-3))
        mask.addCurve(to:pt(0,9),control1:pt(6,4),control2:pt(2.4,9))
        mask.addCurve(to:pt(-7,-2),control1:pt(-2.4,9),control2:pt(-6,4))
        mask.addQuadCurve(to:pt(2,-7.8),control:pt(-1,-3))
        ctx.fill(mask,with:.linearGradient(body,startPoint:pt(-8,-4),endPoint:pt(9,5)))
        stroke(mask,0.42,tint)
        if detail == 0 { return }
        ctx.translateBy(x:pose.gaze*0.85,y:0)
        for s in [-1.0,1.0] {
            let h = pose.blink
            let x = s*3.16
            var eye = Path()
            eye.move(to:pt(x-1.98,0.24))
            eye.addQuadCurve(to:pt(x+1.98,0),control:pt(x,-1.65*h))
            eye.addQuadCurve(to:pt(x-1.98,0.24),control:pt(x,1.52*h))
            ctx.fill(eye,with:rim)
            stroke(eye,0.24,tint)
            if detail == 2 {
                let iris = CGRect(x:x-0.57+pose.gaze*0.55,y:-0.62*h,width:1.18,height:1.4*h)
                ctx.fill(Path(ellipseIn:iris),with:.color(ink))
                var brow = Path()
                brow.move(to:pt(x-1.7*s,-1.65))
                let lift = pose.mood == .listening ? pose.expression : 0
                brow.addQuadCurve(to:pt(x+2.2*s,-2.1),control:pt(x+0.55*s,-3.1-lift))
                stroke(brow,0.39,tint)
            }
        }
        var nose = Path()
        nose.move(to:pt(0,0.7)); nose.addLine(to:pt(-0.72,2.72)); nose.addLine(to:pt(0.55,3.04))
        stroke(nose,0.25,tint.opacity(0.82))
        let smile = [.celebrating,.greeting].contains(pose.mood) ? 1.12*pose.expression : 0.16
        var lips = Path()
        lips.move(to:pt(-2.32,5-smile))
        lips.addQuadCurve(to:pt(2.32,5-smile),control:pt(0,4.55-signal.mouth))
        lips.addQuadCurve(to:pt(-2.32,5-smile),control:pt(0,6.05+3.2*signal.mouth))
        ctx.fill(lips,with:.color(ink))
        stroke(lips,0.39,tint)
    }
}
