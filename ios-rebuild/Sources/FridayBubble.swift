import SwiftUI

/// The live text, background and buttons all feed the same Metal layer.
/// Padding supplies transparent samples between the card and the horizon.
private struct BubbleLens:AnimatableModifier {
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
        let pad = max(42,diameter/2+20)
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
    @AppStorage("gravity.bubbleSpeed") private var speed = 1.0
    @AppStorage("gravity.strength") private var gravity = 0.8
    @AppStorage("gravity.density") private var density = 0.7
    @GestureState private var touching = false
    @State private var progress = 1.0
    @State private var entered = false
    @State private var revealed = 0
    private var animate:Bool { moving && FridayGravity.supported && !voiceOver }
    private var policy:FridayBubblePolicy {
        .init(speaking:voice.speaking,listening:voice.listening,working:owner.busy,
              touching:touching,pinned:owner.bubblePinned,streaming:owner.streaming,
              paused:owner.phase != .active || owner.menu || owner.expanded || owner.keyboard < 2000,
              explicit:owner.dismissRequested,voiceOver:voiceOver)
    }
    private struct Gate:Equatable {
        let policy:FridayBubblePolicy
        let message:String
        let animated:Bool
    }
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            Button { owner.open() } label: {
                Text(verbatim:animate && !owner.suggestionTopic.isEmpty && !owner.bubblePinned ? String(owner.text.prefix(max(1,revealed))) : owner.text).foregroundStyle(.white).font(.callout)
                    .multilineTextAlignment(.leading).lineLimit(5).frame(maxWidth:.infinity,alignment:.leading)
            }.accessibilityHint("Expand conversation").accessibilityIdentifier("friday.bubble.expand")
            ViewThatFits(in:.horizontal) {
                HStack { controls }.fixedSize(horizontal:true,vertical:false)
                VStack(alignment:.leading) { controls }
            }
        }
        .tint(Atlas.gold)
        .padding(.horizontal,14).padding(.top,12)
        .background(.black.opacity(0.95),in:RoundedRectangle(cornerRadius:20))
        .overlay(RoundedRectangle(cornerRadius:20).stroke(Atlas.gold.opacity(0.7)).allowsHitTesting(false))
        .contentShape(RoundedRectangle(cornerRadius:20))
        .simultaneousGesture(DragGesture(minimumDistance:0).updating($touching) { _,held,_ in held = true })
        .onChange(of:touching) { _,held in owner.touchingBubble = held }
        .modifier(BubbleLens(progress:animate ? progress : 0,offset:offset,size:size,diameter:diameter,
                             gravity:gravity,count:FridayBubblePolicy.particles(density:density,conserve:lowPower)))
        .task(id:owner.burst) {
            guard animate,!owner.suggestionTopic.isEmpty else { return }
            while revealed < owner.text.count {
                revealed += 4
                do { try await Task.sleep(for:.milliseconds(70)) } catch { return }
            }
        }
        .task(id:Gate(policy:policy,message:owner.text,animated:animate)) {
            await present(policy,id:identity)
        }
        .onDisappear {
            guard owner.burst == identity else { return }
            owner.touchingBubble = false
            owner.absorbing = false
        }
    }
    @ViewBuilder private var controls:some View {
        Button(owner.bubblePinned ? "Unpin" : "Pin") {
            owner.dismissRequested = false
            owner.bubblePinned.toggle()
            if owner.bubblePinned { owner.respondToSuggestion(true) }
        }.accessibilityIdentifier("friday.bubble.pin").frame(minWidth:44,minHeight:44)
        Button(owner.inConversation ? "Stop" : "Reply") {
            if owner.inConversation { owner.voiceStop = UUID() }
            else { owner.listen() }
        }.accessibilityIdentifier("friday.bubble.reply").frame(minWidth:44,minHeight:44)
        Button("Mute") { muted = true; owner.text = "" }.frame(minWidth:44,minHeight:44)
        Button(owner.dismissRequested ? "Cancel" : "Dismiss") {
            owner.dismissRequested.toggle()
        }.accessibilityIdentifier("friday.bubble.dismiss").frame(minHeight:44)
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
        guard gate.mayClose else { return }
        do {
            let wait = gate.delay(characters:owner.text.count)
            if wait > 0 { try await Task.sleep(for:.seconds(wait + (animate ? duration : 0))) }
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
