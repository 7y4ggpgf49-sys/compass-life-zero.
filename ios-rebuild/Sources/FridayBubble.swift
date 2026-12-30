import SwiftUI

/// Only the live dialogue enters the lens. Controls stay in layout coordinates.
/// Padding supplies transparent samples between the text and the horizon.
struct BubbleLens:AnimatableModifier {
    var progress:Double
    let offset:CGSize
    let size:CGSize
    let diameter:CGFloat
    let gravity:Double
    let count:Int
    var animatableData:Double {
        get { progress }
        set { progress = newValue }
    }
    func body(content:Content) -> some View {
        let pad = max(68,diameter/2+64,abs(offset.height)-size.height/2+diameter/2)
        let center = CGPoint(x:pad + size.width/2 + offset.width,y:pad + size.height/2 + offset.height)
        let shader = ShaderLibrary.default.fridayAbsorb(
            .float2(Float(center.x),Float(center.y)),.float2(Float(size.width),Float(size.height)),
            .float(Float(pad)),.float(Float(diameter*0.176)),.float(Float(progress)),
            .float(Float(gravity)),.float(Float(count)))
        content.padding(pad)
            .layerEffect(shader,maxSampleOffset:CGSize(width:size.width+pad,height:size.height+pad),
                         isEnabled:progress > 0)
            .padding(-pad)
    }
}

struct FridayBubble:View {
    @ObservedObject var owner:LivingFriday
    let identity:UUID
    let offset,size:CGSize
    let diameter:CGFloat
    let moving,lowPower:Bool
    @EnvironmentObject private var voice:CompassVoice
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AppStorage("singularity.mute") private var muted = false
    @AppStorage("gravity.readingSeconds") private var readingSeconds = 14
    @AppStorage("gravity.bubbleSpeed") private var speed = 1.0
    @AppStorage("gravity.strength") private var gravity = 0.8
    @AppStorage("gravity.density") private var density = 0.7
    @GestureState private var touching = false
    @State private var progress = 1.0
    @State private var entered = false
    @State private var cursor = 0
    @State private var sweep = 0.0
    @State private var revealed = 0
    @ScaledMetric(relativeTo:.callout) private var characterWidth:CGFloat = 10
    private var passage:(value:String,next:Int?) {
        guard !voiceOver else { return (owner.text,nil) }
        let width = max(100,size.width-20)
        let lines = type.isAccessibilitySize ? 1 : 3
        return FridayBubblePolicy.passage(owner.text,from:cursor,limit:max(6,Int(width/characterWidth)*lines))
    }
    private struct Turn:Equatable {
        let cursor:Int
        let page:String
        let next:Int?
        let ready,animated:Bool
    }
    private var animate:Bool { moving && FridayGravity.supported && !voiceOver }
    private var policy:FridayBubblePolicy {
        let revealing = animate && cursor == 0 && !owner.suggestionTopic.isEmpty &&
            !owner.bubblePinned && !owner.dismissRequested && revealed < passage.value.count
        return .init(speaking:voice.speaking,listening:voice.listening,working:owner.busy,
              touching:touching,pinned:owner.bubblePinned,streaming:owner.streaming,
              paused:revealing || owner.phase != .active || owner.menu || owner.keyboardReply || owner.keyboard < 2000,
              explicit:owner.dismissRequested,voiceOver:voiceOver)
    }
    private struct Gate:Equatable {
        let policy:FridayBubblePolicy
        let message:String
        let animated:Bool
        let cursor:Int
        let more:Bool
        let readingSeconds:Int
    }
    @AppStorage("gravity.radius") private var radius = 110.0
    @AppStorage("gravity.distort") private var distort = true
    @AppStorage("gravity.audio") private var reactive = true
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dynamicTypeSize) private var type
    private var message: String {
        let value = passage.value.trimmingCharacters(in:.whitespacesAndNewlines)
        return animate && cursor == 0 && !owner.suggestionTopic.isEmpty && !owner.bubblePinned
            ? String(value.prefix(max(1,revealed))) : value
    }

    private var dialogue: some View {
        let ink: Color = scheme == .dark ? .white : .black
        let halo: Color = scheme == .dark ? .black : .white
        let energy = reactive && voice.speaking ? Float(voice.levels.last ?? 0) : 0
        let active = animate && distort && !type.isAccessibilitySize
        let field = Float(radius)
        let gain = Float(gravity)
        let displacement = CGSize(width:offset.width,height:offset.height+22)
        let textSize = CGSize(width:size.width,height:max(1,size.height-44))
        // Reserve the entire passage while it streams so Pin and Reply never shift under a finger.
        return ZStack {
            Text(verbatim:passage.value).hidden().accessibilityHidden(true)
            Text(verbatim:message)
        }
            .font(.callout.weight(.semibold)).foregroundStyle(ink)
            .multilineTextAlignment(.center).lineLimit(type.isAccessibilitySize ? 2 : 5)
            .frame(maxWidth:.infinity).padding(.horizontal,10).padding(.vertical,17)
            .shadow(color:halo,radius:1).shadow(color:halo,radius:2)
            .visualEffect { content, proxy in
                let w = Float(proxy.size.width), h = Float(proxy.size.height)
                let x = w/2 + Float(displacement.width), y = h/2 + Float(displacement.height)
                return content
                    .distortionEffect(ShaderLibrary.default.fridayArc(.float2(w,h),.float2(x,y),.float(energy)),
                                      maxSampleOffset:CGSize(width:0,height:16),isEnabled:active)
                    .distortionEffect(ShaderLibrary.default.fridayLens(.float2(x,y),.float(field),
                                      .float(gain*(0.21+0.05*energy)),.float(energy),.float(energy*2)),
                                      maxSampleOffset:CGSize(width:18,height:18),isEnabled:active)
            }
            .modifier(BubbleLens(progress:animate ? max(progress,sweep) : 0,offset:displacement,size:textSize,
                                 diameter:diameter,gravity:gravity,
                                 count:FridayBubblePolicy.particles(density:density,conserve:lowPower)))
    }
    var body:some View {
        VStack(spacing:0) {
            Button { owner.open() } label: { dialogue.contentShape(Rectangle()) }
                .buttonStyle(.plain).accessibilityLabel(Text(verbatim:owner.text))
                .accessibilityValue(voiceOver ? "" : "Passage offset \(cursor)").accessibilityHint("Expand conversation").accessibilityIdentifier("friday.bubble.expand")
            if #available(iOS 26.0, *) {
                GlassEffectContainer(spacing:4) { controls.buttonStyle(.glass) }
            } else {
                controls.buttonStyle(.bordered).background(.regularMaterial,in:Capsule())
            }
        }
        .simultaneousGesture(DragGesture(minimumDistance:0).updating($touching) { _,held,_ in held = true })
        .onChange(of:touching) { _,held in owner.touchingBubble = held }
        .task(id:owner.burst) {
            guard animate,!owner.suggestionTopic.isEmpty else { return }
            while revealed < passage.value.count {
                revealed += 4
                do { try await Task.sleep(for:.milliseconds(70)) } catch { return }
            }
        }
        .onChange(of:owner.text) { old,new in
            if !new.hasPrefix(old) { cursor = 0 }
        }
        .task(id:Turn(cursor:cursor,page:passage.value,next:passage.next,ready:policy.canAdvance,animated:animate)) {
            await advancePassage()
        }
        .task(id:Gate(policy:policy,message:passage.value,animated:animate,cursor:cursor,more:passage.next != nil,readingSeconds:readingSeconds)) {
            await present(policy,id:identity)
        }
        .onDisappear {
            guard owner.burst == identity else { return }
            owner.sweeping = false
            owner.touchingBubble = false
            owner.absorbing = false
        }
    }
    private var controls:some View {
        HStack(spacing:4) {
            Button {
                owner.dismissRequested = false
                owner.bubblePinned.toggle()
                if owner.bubblePinned { owner.respondToSuggestion(true) }
            } label: { Image(systemName:owner.bubblePinned ? "pin.slash" : "pin") }
            .accessibilityLabel(owner.bubblePinned ? "Unpin" : "Pin")
            .accessibilityIdentifier("friday.bubble.pin")
            Button("Reply") {
                owner.compose()
            }.accessibilityIdentifier("friday.bubble.reply")
            Button {
                if owner.inConversation { owner.voiceStop = UUID() }
                else { owner.listen() }
            } label: { Image(systemName:owner.inConversation ? "stop.fill" : "mic") }
            .accessibilityLabel(owner.inConversation ? "Stop" : "Speak")
            .contextMenu { Button("Mute") { muted = true; owner.voiceStop = UUID(); owner.text = "" } }
            Button { owner.dismissRequested.toggle() } label: {
                Image(systemName:owner.dismissRequested ? "arrow.uturn.backward" : "xmark")
            }.accessibilityLabel(owner.dismissRequested ? "Cancel" : "Dismiss")
                .accessibilityIdentifier("friday.bubble.dismiss")
        }.controlSize(.regular).dynamicTypeSize(...DynamicTypeSize.xLarge)
            .frame(height:44).opacity(owner.absorbing ? 0 : 1).allowsHitTesting(!owner.absorbing)
            .animation(animate ? .easeOut(duration:0.17) : nil,value:owner.absorbing)
    }
    // Credit a half second at most per main-actor wake. A stalled UI cannot
    // consume the reading interval while the controls are unresponsive.
    @MainActor private func waitForReading(_ seconds:Double) async throws {
        for _ in 0..<FridayBubblePolicy.readingTicks(seconds) {
            try await Task.sleep(for:.milliseconds(500))
            try Task.checkCancellation()
        }
    }
    @MainActor private func advancePassage() async {
        guard !Task.isCancelled,owner.burst == identity else { return }
        owner.sweeping = false
        if sweep != 0 { withAnimation(animate ? .easeOut(duration:0.12) : nil) { sweep = 0 } }
        let current = passage
        guard let next = current.next,policy.canAdvance else { return }
        let duration = FridayBubblePolicy.duration(speed:speed)
        let reading = max(2.4,Double(current.value.count)/15)
        do {
            try await waitForReading(reading + (cursor == 0 && animate ? duration : 0))
            guard !Task.isCancelled,owner.burst == identity,policy.canAdvance else { return }
            if animate {
                owner.sweeping = true
                withAnimation(.easeIn(duration:duration*0.52)) { sweep = 1 }
                try await Task.sleep(for:.seconds(duration*0.52))
            }
            guard !Task.isCancelled,owner.burst == identity,policy.canAdvance else { return }
            cursor = next
            owner.sweeping = false
            withAnimation(animate ? .easeOut(duration:duration*0.32) : nil) { sweep = 0 }
        } catch { /* The replacement turn restores readable text on pause. */ }
    }
    @MainActor private func present(_ gate:FridayBubblePolicy,id:UUID) async {
        guard !Task.isCancelled,owner.burst == id else { return }
        let duration = FridayBubblePolicy.duration(speed:speed)
        if !entered {
            entered = true
            withAnimation(animate ? .linear(duration:duration) : nil) { progress = 0 }
        } else if owner.absorbing {
            owner.absorbing = false
            withAnimation(animate ? .easeOut(duration:0.16) : nil) { progress = 0 }
        }
        guard gate.mayClose,gate.explicit || passage.next == nil else { return }
        do {
            guard gate.explicit || readingSeconds != 0 else { return }
            let wait = gate.delay(characters:passage.value.count,minimum:readingSeconds)
            if wait > 0 { try await waitForReading(wait + (animate ? duration : 0)) }
            try Task.checkCancellation()
            guard owner.burst == id,policy.mayClose else { return }
            owner.absorbing = true
            if animate {
                withAnimation(.linear(duration:duration)) { progress = 1 }
                try await Task.sleep(for:.seconds(duration))
            }
            try Task.checkCancellation()
            guard policy.mayClose,owner.burst == id else { return }
            owner.finishBubble(id)
        } catch { /* A new message, interaction or scene change owns the next timer. */ }
    }
}
