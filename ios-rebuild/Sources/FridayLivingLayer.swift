import SwiftUI
import SwiftData
import UIKit

struct FridayLivingLayer:View {
    @ObservedObject var owner:LivingFriday
    @EnvironmentObject private var voice:CompassVoice
    @Environment(\.modelContext) private var db
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("compass.motion") private var motion = true
    @AppStorage("friday.bar") private var visible = true
    @AppStorage("singularity.sleep") private var sleeping = false
    @AppStorage("singularity.focus") private var focus = false
    @AppStorage("singularity.mute") private var muted = false
    @AppStorage("singularity.speech") private var spoken = false
    @State private var proactive:Task<Void,Never>?
    @State private var nextReview = Date()
    @State private var lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
    private var moving:Bool { motion && !reduced && owner.phase == .active }
    var body:some View {
        ZStack {
            if owner.started {
                conversation.opacity(owner.expanded ? 1 : 0)
                    .allowsHitTesting(owner.expanded).accessibilityHidden(!owner.expanded)
            }
            if visible && owner.hiddenUntil == nil && !owner.expanded && !owner.menu {
                SingularityField(owner:owner,moving:moving,lowPower:lowPower)
                    .ignoresSafeArea(.keyboard)
                    .transition(.scale(scale:0.8).combined(with:.opacity))
            }
        }
        .privacySensitive()
        .animation(moving ? .easeInOut(duration:0.27) : nil,value:owner.expanded)
        .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
        }
        .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillChangeFrameNotification)) { note in
            if let rect = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
               let window = owner.window {
                owner.keyboard = window.convert(rect,from:window.screen.coordinateSpace).minY
            }
        }
        .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillHideNotification)) { _ in owner.keyboard = .greatestFiniteMagnitude }
        .onReceive(NotificationCenter.default.publisher(for:ModelContext.didSave)) { notice in
            guard let saved = notice.object as? ModelContext, saved.container === db.container else { return }
            if !owner.busy && !owner.expanded { owner.react(.celebrating,seconds:1.6) }
        }
        .onChange(of:owner.phase) { _,value in if value != .active { stopInitiative() } }
        .onChange(of:sleeping) { _,v in if v { stopInitiative() } }
        .onChange(of:muted) { _,v in if v { stopInitiative() } }
        .onChange(of:focus) { _,v in if v { stopInitiative() } }
        .onChange(of:owner.expanded) { _,v in if v { stopInitiative() } }
        .sheet(isPresented:$owner.menu) { FridayQuickPanel(owner:owner).presentationDetents([.medium,.large]) }
        .task(id:owner.phase) {
            guard owner.phase == .active else { return }
            while !Task.isCancelled {
                if let until = owner.hiddenUntil,until <= Date() { owner.hiddenUntil = nil }
                if Date() >= owner.eventUntil && owner.event != .idle { owner.event = .idle }
                promptIfAppropriate()
                do { try await Task.sleep(for:.seconds(3)) } catch { return }
            }
        }
    }
    private var conversation:some View {
        VStack(spacing:0) {
            HStack {
                Button { owner.minimize() } label: {
                    Label("Minimize",systemImage:"arrow.down.right.and.arrow.up.left").frame(minHeight:44)
                }
                Spacer()
                LivingOrb(owner:owner,diameter:48,moving:moving && owner.expanded,lowPower:lowPower)
                    .onTapGesture(count:2) { owner.listen() }
                    .onTapGesture { owner.minimize() }
                    .accessibilityLabel("Minimize Friday").accessibilityAddTraits(.isButton)
                Spacer()
                Button { owner.menu = true } label: {
                    Label("Commands",systemImage:"slider.horizontal.3").frame(minHeight:44)
                }
            }.font(.subheadline).padding(.horizontal).foregroundStyle(Atlas.gold)
            AssistantScreen(startContext:owner.context,leaveOverlay:{ owner.minimize() })
        }.background(Color.black.ignoresSafeArea())
    }
    private func stopInitiative() {
        if proactive != nil { proactive?.cancel(); proactive = nil; voice.stop() }
        owner.text = ""
    }
    private func promptIfAppropriate() {
        guard visible,!owner.expanded,!owner.menu,owner.hiddenUntil == nil,!owner.busy,!muted,!sleeping,!focus,
              !voice.speaking,!voice.listening,owner.text.isEmpty,owner.keyboard > 2000,
              Date().timeIntervalSince(owner.lastInteraction) > 15,FocusClock.shared.model.session == nil,
              FridayPersonality.allowsInitiative,owner.window?.base?.rootViewController?.presentedViewController == nil else { return }
        guard nextReview <= Date() else { return }
        nextReview = Date().addingTimeInterval(60)
        do {
            guard let message = try FridayPersonality.suggestion(db:db,area:owner.context ?? "") else { return }
            owner.react(.observing)
            owner.say(message,proactive:true)
            FridayPersonality.didPresent()
            if spoken {
                proactive = Task {
                    defer { proactive = nil }
                    guard !Task.isCancelled,!FridayPersonality.isQuiet,!voice.listening,!voice.speaking else { return }
                    try? await voice.speak(message)
                }
            }
        } catch { owner.react(.warning) }
    }
}

private struct LivingOrb:View {
    @ObservedObject var owner:LivingFriday
    let diameter:CGFloat
    let moving:Bool
    let lowPower:Bool
    @EnvironmentObject private var voice:CompassVoice
    @AppStorage("singularity.sleep") private var sleeping = false
    var body:some View {
        let mood = SingularityPolicy.mood(listening:voice.listening,speaking:voice.speaking,busy:owner.busy,working:owner.action,sleeping:sleeping,event:owner.event)
        let level = voice.listening || voice.speaking ? Double(voice.levels.last ?? 0) : 0
        SingularityRenderer(diameter:diameter,state:mood,amplitude:level,moving:moving,lowPower:lowPower)
            .frame(width:max(44,diameter),height:max(44,diameter))
            .accessibilityElement(children:.ignore)
            .accessibilityLabel("Friday").accessibilityValue(mood.rawValue)
    }
}

private struct SingularityField:View {
    @ObservedObject var owner:LivingFriday
    let moving:Bool
    let lowPower:Bool
    @EnvironmentObject private var voice:CompassVoice
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AppStorage("singularity.diameter") private var size = 56.0
    @AppStorage("singularity.roam") private var roam = true
    @AppStorage("singularity.x") private var x = 0.97
    @AppStorage("singularity.y") private var y = 0.10
    @AppStorage("singularity.sleep") private var sleeping = false
    @AppStorage("singularity.focus") private var focus = false
    @AppStorage("singularity.mute") private var muted = false
    @State private var point:CGPoint?
    @State private var dragStart:CGPoint?
    @State private var bubbleSize = CGSize(width:260,height:120)
    @State private var nextExplore = Date().addingTimeInterval(8)
    private var diameter:CGFloat { min(80,max(40,size)) }
    private var pinned:Bool {
        sleeping || focus || !moving || lowPower || voiceOver || !roam ||
        voice.listening || voice.speaking || owner.busy || !owner.text.isEmpty ||
        FocusClock.shared.model.session != nil || owner.manualUntil > Date()
    }
    private func saved(_ b:CGRect) -> CGPoint {
        CGPoint(x:b.minX+b.width*x,y:b.minY+b.height*y)
    }
    var body:some View {
        GeometryReader { proxy in
            let screen = proxy.frame(in:.global)
            let bounds = SingularityPolicy.bounds(screen,diameter:diameter,keyboard:owner.keyboard)
            let center = SingularityPolicy.clamp(point ?? saved(bounds),bounds)
            let origin = screen.origin
            ZStack(alignment:.topLeading) {
                LivingOrb(owner:owner,diameter:diameter,moving:moving,lowPower:lowPower)
                    .contentShape(Circle())
                    .background(FridayHitZone())
                    .gesture(drag(center,bounds))
                    .simultaneousGesture(taps)
                    .onLongPressGesture(minimumDuration:0.48) { owner.menu = true }
                    .accessibilityAction(named:"Start or stop listening") { owner.listen() }
                    .accessibilityAction(named:"Quick commands") { owner.menu = true }
                    .accessibilityAction { owner.open() }
                    .position(x:center.x-origin.x,y:center.y-origin.y)
                if !owner.text.isEmpty && !muted {
                    let available = CGRect(x:screen.minX+8,y:screen.minY+6,width:screen.width-16,
                                           height:max(110,min(owner.keyboard,screen.maxY)-screen.minY-12))
                    let anchor = SingularityPolicy.bubble(center:center,size:bubbleSize,screen:available,diameter:diameter)
                    bubble.frame(width:min(292,available.width))
                        .background(FridayHitZone(bubble:true))
                        .background(GeometryReader { geometry in
                            Color.clear.onChange(of:geometry.size,initial:true) { _,v in bubbleSize = v }
                        })
                        .overlay { SingularityBurst(moving:moving && !lowPower).id(owner.burst).allowsHitTesting(false) }
                        .position(x:anchor.x-origin.x,y:anchor.y-origin.y)
                        .transition(.scale(scale:0.65).combined(with:.opacity))
                }
            }
            .animation(moving ? .easeOut(duration:0.25) : nil,value:owner.text.isEmpty)
            .onChange(of:bounds,initial:true) { _,b in settle(saved(b),in:b,animate:false) }
            .onChange(of:owner.reset) { _,_ in settle(saved(bounds),in:bounds,animate:false) }
            .onChange(of:owner.area) { _,_ in
                owner.lastInteraction = Date()
                guard !pinned else { return }
                owner.react(.following)
                settle(CGPoint(x:bounds.maxX,y:bounds.minY+20),in:bounds,animate:true)
            }
            .task(id:bounds) {
                while !Task.isCancelled {
                    do { try await Task.sleep(for:.seconds(lowPower ? 5 : 1.5)) } catch { return }
                    guard owner.phase == .active, dragStart == nil else { continue }
                    let current = point ?? saved(bounds)
                    if !pinned && Date() >= nextExplore {
                        owner.react(Bool.random() ? .curiosity : .observing)
                        let goal = CGPoint(x:Bool.random() ? bounds.maxX : bounds.minX,y:CGFloat.random(in:bounds.minY...bounds.maxY))
                        settle(goal,in:bounds,animate:true)
                        nextExplore = Date().addingTimeInterval(Double.random(in:9...24))
                    } else if !voiceOver { settle(current,in:bounds,animate:moving) }
                }
            }
        }
    }
    private func settle(_ goal:CGPoint,in b:CGRect,animate:Bool) {
        let list = owner.obstacles()
        let target = SingularityPolicy.place(goal,within:b,diameter:diameter,avoiding:list)
        guard target != point else { return }
        withAnimation(animate ? .easeInOut(duration:1.45) : nil) { point = target }
    }
    private func drag(_ center:CGPoint,_ b:CGRect) -> some Gesture {
        DragGesture(minimumDistance:6,coordinateSpace:.global)
            .onChanged { value in
                if dragStart == nil { dragStart = center }
                let p = dragStart ?? center
                point = SingularityPolicy.clamp(CGPoint(x:p.x+value.translation.width,y:p.y+value.translation.height),b)
                owner.react(.following)
            }
            .onEnded { _ in
                dragStart = nil
                settle(point ?? center,in:b,animate:moving)
                let p = point ?? center
                x = (p.x-b.minX)/max(1,b.width)
                y = (p.y-b.minY)/max(1,b.height)
                owner.lastInteraction = Date()
                owner.manualUntil = Date().addingTimeInterval(60)
            }
    }
    private var taps:some Gesture {
        TapGesture(count:2).exclusively(before:TapGesture()).onEnded { which in
            switch which {
            case .first: owner.listen()
            case .second: owner.open()
            }
        }
    }
    private var bubble:some View {
        VStack(alignment:.leading,spacing:0) {
            Button { owner.open() } label: {
                Text(verbatim:owner.text).foregroundStyle(.white).font(.callout)
                    .multilineTextAlignment(.leading).lineLimit(4).frame(maxWidth:.infinity,alignment:.leading)
            }
            HStack {
                Button("Mute") { muted = true; owner.text = "" }
                Spacer()
                Button("Dismiss") { owner.text = "" }
            }.frame(minHeight:44)
        }.padding(.horizontal,14).padding(.top,12).background(.black.opacity(0.95),in:RoundedRectangle(cornerRadius:20))
         .overlay(RoundedRectangle(cornerRadius:20).stroke(Atlas.gold.opacity(0.7)))
    }
}
