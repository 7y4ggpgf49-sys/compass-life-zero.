import SwiftUI

/// A noninteractive calibration strip. Uses the production shader and voice
/// observer and has no model, networking, microphone or gesture recognizers.
struct GravityPreview:View {
    @ObservedObject var owner:LivingFriday
    @Environment(\.scenePhase) private var phase
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.verticalSizeClass) private var vertical
    @AppStorage("singularity.diameter") private var size = 48.0
    @AppStorage("gravity.radius") private var radius = 110.0
    @AppStorage("gravity.strength") private var strength = 0.8
    @AppStorage("gravity.density") private var density = 0.7
    @AppStorage("gravity.distort") private var distort = true
    @AppStorage("gravity.travel") private var travel = 1.0
    @AppStorage("singularity.roam") private var roam = true
    @AppStorage("compass.motion") private var motion = true
    @AppStorage("singularity.sleep") private var sleep = false
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    @State private var start = ProcessInfo.processInfo.systemUptime

    private var active:Bool { phase == .active && motion && !reduce && !voiceOver && !sleep }
    private var moving:Bool { active && !lowPower && roam }

    var body:some View {
        GeometryReader { proxy in
            TimelineView(.animation(minimumInterval:1.0/60,paused:!moving)) { _ in
                let t = ProcessInfo.processInfo.systemUptime-start
                let x = moving ? 0.5 + 0.29*sin(t*travel) : 0.5
                let center = CGPoint(x:proxy.size.width*CGFloat(x),y:proxy.size.height/2)
                preview(center,t)
            }
        }
        .frame(height:vertical == .compact ? 84 : 110)
        .clipped().background(Color.black)
        .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    private func preview(_ center:CGPoint,_ time:Double) -> some View {
        let diameter = CGFloat(min(80,max(30,size)))
        let lens = ShaderLibrary.default.fridayLens(.float2(Float(center.x),Float(center.y)),
            .float(Float(radius)),.float(Float(strength)),.float(moving ? 1 : 0),.float(Float(time*7)))
        return ZStack {
            VStack(spacing:8) {
                Divider().overlay(Atlas.gold.opacity(0.35))
                HStack {
                    Image(systemName:"sparkles")
                    Text("F R I D A Y").font(.headline)
                    Image(systemName:"waveform")
                }.foregroundStyle(Atlas.gold)
                Divider().overlay(Atlas.gold.opacity(0.35))
            }
            .frame(maxWidth:.infinity,maxHeight:.infinity)
            .distortionEffect(lens,maxSampleOffset:CGSize(width:22,height:22),
                              isEnabled:active && !lowPower && FridayGravity.supported && distort && strength > 0)
            if active && !lowPower && FridayGravity.supported && density > 0 {
                InfallField(radius:CGFloat(radius),diameter:diameter,density:density)
                    .position(center)
            }
            LivingOrb(owner:owner,diameter:diameter,moving:active,lowPower:lowPower).position(center)
        }
    }
}
