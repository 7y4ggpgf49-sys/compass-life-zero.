import SwiftUI

struct FridayBubble:View {
    @ObservedObject var owner:LivingFriday
    let identity:UUID
    let moving,lowPower:Bool
    @EnvironmentObject private var voice:CompassVoice
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AppStorage("singularity.mute") private var muted = false
    @AppStorage("gravity.readingSeconds") private var readingSeconds = 14
    @AppStorage("gravity.bubbleSpeed") private var speed = 1.0
    @GestureState private var touching = false
    @State private var progress = 1.0
    @State private var entered = false
    @State private var cursor = 0
    @State private var sweep = 0.0
    @State private var revealed = 0
    @AppStorage("cinema.dialogue") private var appearance = "Automatic"
    @AppStorage("cinema.glass") private var transparency = 0.68
    @AppStorage("cinema.type") private var magnification = 1.0
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo:.callout) private var fontSize:CGFloat = 15
    @ScaledMetric(relativeTo:.callout) private var characterWidth:CGFloat = 10
    @Environment(\.verticalSizeClass) private var heightClass
    @State private var availableWidth:CGFloat = 300
    private var passage:(value:String,next:Int?) {
        guard !voiceOver else { return (owner.text,nil) }
        let width = max(100,availableWidth-32)
        let lines = type.isAccessibilitySize || heightClass == .compact ? 1 : 3
        return FridayBubblePolicy.passage(owner.text,from:cursor,limit:max(6,Int(width/(characterWidth*magnification))*lines))
    }
    private struct Turn:Equatable {
        let cursor:Int
        let page:String
        let next:Int?
        let ready,animated:Bool
    }
    private var animate:Bool { moving && !voiceOver && !still }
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
    @AppStorage("presence.still") private var still = false
    @AppStorage("presence.panel") private var panel = true
    @Environment(\.dynamicTypeSize) private var type
    private var message: String {
        let value = passage.value.trimmingCharacters(in:.whitespacesAndNewlines)
        return animate && cursor == 0 && !owner.suggestionTopic.isEmpty && !owner.bubblePinned
            ? String(value.prefix(max(1,revealed))) : value
    }

    @ViewBuilder private var material:some View {
        let shape = RoundedRectangle(cornerRadius:20,style:.continuous)
        if opaque || contrast == .increased || appearance == "Subtitles" {
            shape.fill(Color(uiColor:.secondarySystemBackground))
        } else if #available(iOS 26.0,*), appearance != "Holographic" {
            shape.fill(.clear).glassEffect(.regular,in:shape).opacity(max(0.5,transparency))
        } else {
            shape.fill(.regularMaterial).opacity(panel ? max(0.6,transparency) : 0.5)
        }
    }
    private var dialogue:some View {
        ZStack(alignment:.leading) {
            Text(verbatim:passage.value).hidden().accessibilityHidden(true)
            Text(verbatim:message)
        }
        .lineLimit(heightClass == .compact || type.isAccessibilitySize ? 1 : 3,
                    reservesSpace:cursor != 0 || passage.next != nil)
        .multilineTextAlignment(.leading)
        .font(.system(size:fontSize*magnification,weight:.medium))
        .foregroundStyle(.primary)
        .frame(maxWidth:.infinity,minHeight:44,alignment:.leading)
        .padding(.horizontal,12)
    }

    var body:some View {
        VStack(spacing:0) {
            // Only the text changes during a page turn. Keep both the button and
            // the action row opaque, stationary and interactive throughout.
            Button { owner.open() } label: {
                dialogue.opacity(animate ? 1 - max(progress,sweep) : 1)
                    .contentShape(Rectangle())
            }
                .buttonStyle(.plain).accessibilityLabel(Text(verbatim:owner.text))
                .contextMenu {
                    Button("Copy reply") { UIPasteboard.general.string = owner.text }
                    Button("Read full reply") { owner.open() }
                    Button("Replay speech") {
                        Task { try? await voice.speak(owner.text,interruptible:true) }
                    }.disabled(muted || FridayPersonality.isQuiet || UserDefaults.standard.bool(forKey:"singularity.sleep") || voice.listening || voice.speaking)
                }
                .accessibilityValue(voiceOver ? "" : "Passage offset \(cursor)").accessibilityHint("Expand conversation").accessibilityIdentifier("friday.bubble.expand")
            Divider().padding(.horizontal,12)
            controls
        }
        .onGeometryChange(for:CGFloat.self) { $0.size.width } action: { availableWidth = $0 }
        .background(material)
        .overlay(alignment:.leading) {
            Capsule().fill(LinearGradient(colors:[.orange,.yellow],startPoint:.top,endPoint:.bottom))
                .frame(width:3).padding(.vertical,18).allowsHitTesting(false).accessibilityHidden(true)
        }
        .allowsHitTesting(!owner.absorbing)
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
        HStack(spacing:0) {
            Button {
                owner.dismissRequested = false
                owner.bubblePinned.toggle()
                if owner.bubblePinned { owner.respondToSuggestion(true) }
            } label: { Image(systemName:owner.bubblePinned ? "pin.slash" : "pin").frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle()) }
            .accessibilityLabel(owner.bubblePinned ? "Unpin" : "Pin")
            .accessibilityIdentifier("friday.bubble.pin")
            Button { owner.compose() } label: {
                Image(systemName:"arrowshape.turn.up.left")
                    .frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle())
            }.accessibilityLabel("Reply").accessibilityIdentifier("friday.bubble.reply")
            Button {
                if owner.inConversation { owner.voiceStop = UUID() }
                else { owner.listen() }
            } label: { Image(systemName:owner.inConversation ? "stop.fill" : "mic").frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle()) }
            .accessibilityIdentifier("friday.bubble.mic")
            .accessibilityLabel(owner.inConversation ? "Stop" : "Speak")
            .contextMenu { Button("Mute") { muted = true; owner.voiceStop = UUID(); owner.text = "" } }
            Button { owner.dismissRequested.toggle() } label: {
                Image(systemName:owner.dismissRequested ? "arrow.uturn.backward" : "xmark").frame(maxWidth:.infinity,minHeight:44).contentShape(Rectangle())
            }.accessibilityLabel(owner.dismissRequested ? "Cancel" : "Dismiss")
                .accessibilityIdentifier("friday.bubble.dismiss")
        }.buttonStyle(.plain).font(.body.weight(.medium))
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .padding(.horizontal,6)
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
