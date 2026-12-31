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
    var pointing:CGPoint? = nil
    var yaw:Double = 0
    var transport:Double = 0
    @AppStorage("cinema.profile") private var performance = FrameProfile.automatic.rawValue
    @AppStorage("cinema.rate") private var rate = 60
    @AppStorage("cinema.accent") private var secondary = 0x183446
    @AppStorage("cinema.surface") private var surface = 2
    @AppStorage("cinema.eyes") private var eyes = 0.5
    @AppStorage("cinema.hair") private var hair = 0.25
    @AppStorage("cinema.face") private var face = 0.5
    @AppStorage("cinema.motion") private var pace = 1.0
    @State private var visible = false
    var accentOverride:Int? = nil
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
    @State private var critical = ProcessInfo.processInfo.thermalState == .critical
    @State private var constrained = FridayLivingLayer.conserve
    @AppStorage("compass.motion") private var motion = true

    private var stillImage:Bool { critical || !moving || !motion || reduce || reader || still || phase != .active || state == .sleeping }
    private var conserve:Bool { lowPower || pressure || constrained || quality == 0 }
    private var speed:Double { min(1,hypot(velocity.x,velocity.y)/95) }
    private var form:FridayForm {
        .resolve(preferred:preferred,automatic:automatic,compact:!stage,conserve:pressure,
                 engaged:[.speaking,.listening,.approval].contains(state),travel:speed > 0.32)
    }
    private var active:Bool { visible && !stillImage && form != .minimal }
    var body:some View {
        let appearance = form
        let profile = FrameProfile(rawValue:performance) ?? .automatic
        let quiet = conserve || profile == .battery
        let audio = FridaySignal(speaking:state == .speaking,listening:state == .listening,
                                 amplitude:stillImage ? 0 : amplitude,frequency:frequency)
        let energy = FridayEnergy.forMood(state)
        let frequency = profile.rate(maximum:UIScreen.main.maximumFramesPerSecond,low:quiet,custom:rate)
        ZStack(alignment:.bottomTrailing) {
            TintedRig(energy:energy,override:accentOverride,input:PresenceInput(
                    direction:pointing,yaw:yaw,transport:stillImage ? 0 : transport,detailed:stage && !quiet && detail>0,mood:state,form:appearance,signal:audio,active:active,quiet:quiet,dissolving:dispersing && active,
                    travel:active ? speed : 0,turn:active ? velocity.x/100 : 0,expression:expression,gestures:gesture,
                    brightness:brightness,density:density,point:point,swirl:turbulence,ambient:ambient && !quiet ? light : 0,
                    speed:pace,color:energy.rgb,accent:secondary,material:surface,detail:quiet ? min(detail,1) : detail,
                    rate:frequency,eyes:eyes,hair:hair,face:face))
                    .opacity(min(1,max(0.4,opacity)))
            if state != .idle {
                Image(systemName:state.presenceSymbol).font(.system(size:min(18,diameter*0.22),weight:.semibold))
                    .padding(3).background(.regularMaterial,in:Circle())
            }
        }
        .animation(active ? .easeInOut(duration:0.22) : nil,value:energy)
        .frame(width:diameter,height:diameter)
        .onReceive(NotificationCenter.default.publisher(for:ProcessInfo.thermalStateDidChangeNotification)) { _ in
            constrained = FridayLivingLayer.conserve
            critical = ProcessInfo.processInfo.thermalState == .critical
        }
        .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in
            constrained = FridayLivingLayer.conserve
        }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.didReceiveMemoryWarningNotification)) { _ in pressure = true }
        .onDisappear { visible = false }
        .onAppear {
            critical = ProcessInfo.processInfo.thermalState == .critical
            constrained = FridayLivingLayer.conserve
            visible = true
        }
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


private struct TintedRig:View {
    @AppStorage private var rgb:Int
    @AppStorage private var gain:Double
    let input:PresenceInput
    let custom:Int?
    init(energy:FridayEnergy,override:Int?,input:PresenceInput) {
        self.input = input;self.custom = override
        _rgb = AppStorage(wrappedValue:energy.rgb,energy.key)
        _gain = AppStorage(wrappedValue:1.0,"gravity.state."+input.mood.rawValue)
    }
    private var adjusted:PresenceInput {
        var frame = input
        frame.color = custom ?? rgb
        frame.brightness *= min(1.5,max(0.5,gain))
        return frame
    }
    var body:some View { PresenceScene(input:adjusted) }
}
