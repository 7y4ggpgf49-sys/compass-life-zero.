import SwiftUI

struct FridaySurface:View {
    @ObservedObject var owner:LivingFriday
    @ObservedObject private var verification = VerificationStore.shared
    @EnvironmentObject private var voice:CompassVoice
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AppStorage("friday.bar") private var visible = true
    @AppStorage("singularity.mute") private var muted = false
    @AppStorage("compass.motion") private var motion = true
    @AppStorage("recovery.pause.effects") private var paused = false
    @AppStorage("presence.still") private var still = false
    private var mode:FridayPresenceController {
        .select(active:owner.phase == .active && owner.awake && (visible || owner.direct) && owner.hiddenUntil == nil,
                occupied:owner.cinematic || owner.preview || owner.menu || owner.keyboardReply || owner.reviewMessage != nil ||
                    owner.keyboard < 2000 || verification.activeGuidance || (owner.expanded && !owner.direct),
                message:!owner.text.isEmpty && (!muted || owner.direct),
                listening:voice.listening,speaking:voice.speaking,thinking:owner.busy && owner.direct)
    }
    var body:some View {
        let state = mode
        let animate = motion && !reduce && !voiceOver && !paused && !still && !FridayLivingLayer.conserve
        if state != .standby {
            VStack(spacing:0) {
                if state == .message {
                    FridayBubble(owner:owner,identity:owner.burst,
                                 moving:animate,lowPower:!animate)
                        .id(owner.burst).frame(maxWidth:540).padding(.horizontal,12).padding(.vertical,6)
                        .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { owner.bubbleFrame = $0 }
                        .onDisappear { owner.bubbleFrame = .zero }
                        .privacySensitive()
                } else {
                    HStack {
                        Button { owner.open() } label: {
                            Label(state.rawValue,systemImage:state == .reasoning ? "brain" : "waveform")
                                .frame(minHeight:44)
                        }
                        Spacer()
                        if state != .reasoning {
                            if animate { FridayAudioMeterStrip().environmentObject(voice) }
                            Button("Stop") { owner.voiceStop = UUID(); voice.stop() }.frame(minHeight:44)
                        }
                    }.padding(.horizontal).background(.bar)
                    .tint(state == .listening ? Color.blue : state == .reasoning ? Color.purple : Color.primary)
                }
            }.frame(maxWidth:.infinity).background(Color(uiColor:.systemBackground)).modifier(FridaySurfaceBounds(owner:owner)).accessibilityElement(children:.contain).accessibilityIdentifier("friday.surface")
        }
    }
}

private struct FridayAudioMeterStrip:View {
    @AppStorage("gravity.audio") private var enabled = true
    @AppStorage("gravity.voiceGain") private var gain = 1.0
    private func amplitude(_ level:Float) -> CGFloat { CGFloat(min(1,max(0,Double(level)*gain))) }
    @EnvironmentObject private var voice:CompassVoice
    var body:some View {
        HStack(spacing:2) {
            if enabled { ForEach(Array(voice.levels.indices.suffix(12)),id:\.self) { index in
                Capsule().fill(.orange).frame(width:3,height:2+22*amplitude(voice.levels[index]))
            }
            }
        }.frame(height:28).accessibilityHidden(true).allowsHitTesting(false)
    }
}
