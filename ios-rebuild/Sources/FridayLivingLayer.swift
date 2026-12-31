import SwiftUI
import SwiftData
import UIKit
import Combine

struct FridayLivingLayer:View {
    @ObservedObject var owner:LivingFriday
    let settings:Bool
    let screen:CGRect
    @EnvironmentObject private var voice:CompassVoice
    @Environment(\.modelContext) private var db
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("compass.motion") private var motion = true
    @AppStorage("friday.bar") private var visible = true
    @AppStorage("singularity.sleep") private var sleeping = false
    @AppStorage("singularity.focus") private var focus = false
    @AppStorage("singularity.mute") private var muted = false
    @AppStorage("singularity.speech") private var spoken = true
    @AppStorage("friday.greeting") private var greeting = true
    @AppStorage("friday.automic") private var autoMic = false
    @AppStorage("compass.friday.repeat") private var continuous = false
    @AppStorage("friday.initiative.enabled") private var enabled = true
    @AppStorage("recovery.pause.initiative") private var paused = false
    @State private var vortex = false
    @State private var initiativeID = UUID()
    @State private var proactive:Task<Void,Never>?
    @State private var nextReview = Date()
    static var conserve:Bool {
        let info = ProcessInfo.processInfo
        return info.isLowPowerModeEnabled || info.thermalState == .serious || info.thermalState == .critical
    }
    @State private var lowPower = FridayLivingLayer.conserve
    @AppStorage("presence.still") private var still = false
    private var moving:Bool { motion && !still && !reduced && owner.phase == .active }
    private var display:some View {
        ZStack {
            if owner.modalHosts.isEmpty && visible && owner.awake && owner.hiddenUntil == nil && !owner.preview {
                SingularityField(owner:owner,moving:moving && !owner.menu,lowPower:lowPower,settings:settings,screen:screen,vortex:vortex)
                    .allowsHitTesting(!owner.menu)
                    .ignoresSafeArea(.keyboard)
                    .transition(.scale(scale:0.8).combined(with:.opacity))
            }
        }
        .animation(moving ? .easeInOut(duration:0.27) : nil,value:owner.expanded)
        .onReceive(NotificationCenter.default.publisher(for:.NSProcessInfoPowerStateDidChange)) { _ in
            lowPower = Self.conserve
        }
        .onReceive(NotificationCenter.default.publisher(for:ProcessInfo.thermalStateDidChangeNotification)) { _ in
            lowPower = Self.conserve
        }
        .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillChangeFrameNotification)) { note in
            if let rect = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect,
               let window = owner.window {
                let local = window.convert(rect,from:window.screen.coordinateSpace)
                owner.keyboard = SingularityPolicy.keyboardEdge(local,in:window.bounds)
            }
        }
        .onReceive(NotificationCenter.default.publisher(for:UIResponder.keyboardWillHideNotification)) { _ in owner.keyboard = .greatestFiniteMagnitude }
        .onReceive(NotificationCenter.default.publisher(for:ModelContext.didSave)) { notice in
            guard let saved = notice.object as? ModelContext, saved.container === db.container else { return }
            nextReview = Date().addingTimeInterval(3)

        }
    }

    private var responsiveDisplay:some View {
        display
        .onChange(of:voice.speaking) { _,active in
            Stability.shared.mark(.friday,mood:active ? .speaking : (voice.listening ? .listening : .idle))
        }
        .onChange(of:voice.listening) { _,active in
            Stability.shared.mark(.friday,mood:active ? .listening : (voice.speaking ? .speaking : .idle))
        }
        .onChange(of:visible) { _,value in if value { owner.awake = true } else { stopInitiative() } }
        .onChange(of:owner.area) { _,_ in
            nextReview = Date().addingTimeInterval(3)
            if !owner.busy && owner.event == .idle { owner.react(.navigating,seconds:1) }
        }
        .onChange(of:settings || owner.menu || !enabled) { _,blocked in
            if blocked && proactive != nil { stopInitiative() }
        }
        .onDisappear { stopInitiative(); voice.stop() }
        .onReceive(NotificationCenter.default.publisher(for:UIApplication.protectedDataWillBecomeUnavailableNotification)) { _ in
            stopInitiative()
            voice.stop()
        }
    }

    var body:some View {
        responsiveDisplay
        .onChange(of:owner.phase) { _,value in if value != .active { stopInitiative(); if voice.listening || voice.speaking || value == .background { voice.stop() } } }
        .onChange(of:sleeping) { _,v in if v { stopInitiative(); voice.stop() } }
        .onChange(of:muted) { _,v in if v { stopInitiative(); voice.stop() } }
        .onChange(of:focus) { _,v in if v { stopInitiative(); voice.stop() } }
        .onChange(of:owner.expanded) { _,v in if v { stopInitiative() } }
        .sheet(isPresented:Binding(get:{ owner.menu && owner.modalHosts.isEmpty },set:{ owner.menu = $0 })) { FridayQuickPanel(owner:owner).presentationDetents([.medium,.large]) }
        .onChange(of:paused) { _,off in if off && proactive != nil { stopInitiative() } }
        .task(id:owner.phase == .active && !paused) { await runWhileActive() }
    }

    @MainActor private func runWhileActive() async {
        guard owner.phase == .active, Stability.Service.initiative.enabled else { return }
        if !owner.didWake && owner.awake && visible && !sleeping && !focus {
            owner.restoreConversation(db:db)
            owner.greetingRequested = true
            owner.react(.greeting)
            if moving && !lowPower && !UIAccessibility.isVoiceOverRunning {
                vortex = true
                do { try await Task.sleep(for:.milliseconds(35)) } catch { vortex = false; return }
                withAnimation(.easeOut(duration:1.15)) { vortex = false }
            }
            do { try await Task.sleep(for:.milliseconds(1350)) } catch { return }
            owner.didWake = true
        }
        while !Task.isCancelled {
            if let until = owner.hiddenUntil,until <= Date() { owner.hiddenUntil = nil }
            if Date() >= owner.eventUntil && owner.event != .idle { owner.event = .idle }
            if proactive != nil && FridayPersonality.isQuiet { stopInitiative() }
            if owner.greetingRequested {
                // An interruption can invalidate the approach while an opening is in flight.
                // Keep it pending until an eligible presentation or an explicit policy decision.
                if proactive == nil && available && owner.text.isEmpty { promptIfAppropriate(startup:true) }
            } else { promptIfAppropriate() }
            do { try await Task.sleep(for:.seconds(3)) } catch { return }
        }
    }
    private func stopInitiative() {
        initiativeID = UUID()
        owner.approach = false
        if proactive != nil { proactive?.cancel(); proactive = nil; voice.stop() }
        owner.text = ""
    }
    private var available:Bool {
        !paused && !owner.inSetup && !settings && visible && owner.awake && !owner.expanded && !owner.menu && !owner.preview &&
        owner.hiddenUntil == nil && !owner.busy && !muted && !sleeping && !focus &&
        !owner.keyboardReply && owner.reviewMessage == nil && !owner.inConversation && !voice.speaking && !voice.listening && !voice.recovering && owner.keyboard > 2000 &&
        owner.phase == .active && owner.window?.rootViewController?.presentedViewController == nil &&
        !FridayPersonality.isQuiet
    }
    private func beginInput() {
        guard available,!owner.bubblePinned,!owner.touchingBubble,!owner.dismissRequested,
              FridayPersonalityPolicy.automaticInput(enabled:autoMic,authorized:CompassVoice.inputGranted,
                active:owner.phase == .active,silent:FridayPersonality.isQuiet,speaking:voice.speaking,working:owner.busy)
        else { return }
        owner.listen()
    }
    private func promptIfAppropriate(startup:Bool = false) {
        guard Stability.Service.initiative.enabled else { return }
        let arguments = ProcessInfo.processInfo.arguments
        guard !arguments.contains("-FridayCheck") || arguments.contains("-FridayWakeCheck") else {
            owner.greetingRequested = false
            return
        }
        guard proactive == nil,
              owner.text.isEmpty, startup || (nextReview <= Date() && Date().timeIntervalSince(owner.lastInteraction) > 15),
              available else { return }
        nextReview = Date().addingTimeInterval(120)
        guard enabled,(!startup || greeting),FridayPersonality.allowsInitiative else {
            if startup { owner.greetingRequested = false; beginInput() }
            return
        }
        do {
            guard let seed = try FridayPersonality.suggestion(db:db,area:owner.context ?? "",greeting:startup,hasChat:owner.restoredConversation != nil) else {
                if startup { owner.greetingRequested = false; beginInput() }
                return
            }
            let topic = FridayPersonality.topic
            let token = UUID()
            initiativeID = token
            owner.approach = true
            owner.react(startup ? .greeting : .observing)
            proactive = Task { @MainActor in
                defer {
                    if initiativeID == token { owner.approach = false; proactive = nil }
                }
                var message = seed
                // Startup uses the local contextual seed without waiting for model warm-up.
                if !startup && topic == "casual" && CompassIntelligence.available {
                    let request = "Compose one fresh, short conversational opening inspired by this context. Ask at most one question. Never invent facts, give commands or imply a task was done. Return only your sentence. " + seed
                    if let result = try? await CompassIntelligence.reply(request,history:[]),result.count <= 240 {
                        message = result
                    }
                }
                do { try await Task.sleep(for:.milliseconds(650)) } catch { return }
                guard initiativeID == token,available,owner.text.isEmpty,FridayPersonality.allowsInitiative else { return }
                owner.approach = false
                owner.suggestionTopic = topic
                owner.say(message,proactive:true)
                guard owner.text == message else { return }
                if startup { owner.greetingRequested = false }
                FridayPersonality.didPresent()
                if spoken {
                    do {
                        try await Task.sleep(for:.milliseconds(350))
                        guard initiativeID == token,available,!owner.text.isEmpty,!owner.dismissRequested else { return }
                        try await voice.speak(message,interruptible:autoMic)
                    } catch { return }
                }
                if autoMic && (startup || (spoken && (continuous || message.hasSuffix("?") || voice.wasInterruptedByUser))) {
                    do { try await Task.sleep(for:.milliseconds(500)) } catch { return }
                    if initiativeID == token { beginInput() }
                }
            }
        } catch {
            if startup { owner.greetingRequested = false }
            owner.react(.warning)
        }
    }
}

struct LivingOrb:View {
    @ObservedObject var owner:LivingFriday
    let diameter:CGFloat
    let moving:Bool
    let lowPower:Bool
    var velocity = CGPoint.zero
    var stage = false
    var pointing:CGPoint? = nil
    var yaw:Double = 0
    var transport:Double = 0
    @AppStorage("gravity.audio") private var audio = true
    @AppStorage("gravity.voiceGain") private var voiceGain = 1.0
    @EnvironmentObject private var voice:CompassVoice
    @AppStorage("singularity.sleep") private var sleeping = false
    var body:some View {
        let mood = owner.presentation(voice)
        let level = audio && (voice.listening || voice.speaking) ? min(1,Double(voice.levels.last ?? 0)*voiceGain) : 0
        FridayPortrait(diameter:diameter,state:mood,amplitude:level,frequency:voice.brightness,
                       moving:moving,lowPower:lowPower,dispersing:owner.absorbing || owner.sweeping,
                       velocity:velocity,stage:stage,pointing:pointing,yaw:yaw,transport:transport)
            .frame(width:diameter,height:diameter)
            .accessibilityElement(children:.ignore)
            .accessibilityLabel("Friday").accessibilityValue(mood.rawValue)
    }
}

/// Restrict the measured companion container to its two interactive islands.
/// Never override child accessibilityHidden flags on the parent container.
private struct FridayTouchRegion:Shape {
    let center:CGPoint
    let diameter:CGFloat
    let bubble:CGRect?
    func path(in rect:CGRect) -> Path {
        var path = Path()
        path.addEllipse(in:CGRect(x:center.x-diameter/2,y:center.y-diameter/2,width:diameter,height:diameter))
        if let bubble { path.addRoundedRect(in:bubble,cornerSize:CGSize(width:20,height:20)) }
        return path
    }
}

struct SingularityField:View {
    @ObservedObject var owner:LivingFriday
    let moving:Bool
    let lowPower:Bool
    let settings:Bool
    let screen:CGRect
    let vortex:Bool
    @EnvironmentObject private var voice:CompassVoice
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AppStorage("singularity.diameter") private var size = 48.0
    @AppStorage("singularity.roam") private var roam = true
    @AppStorage("singularity.x") private var x = 0.97
    @AppStorage("singularity.y") private var y = 0.10
    @AppStorage("singularity.sleep") private var sleeping = false
    @AppStorage("singularity.focus") private var focus = false
    @AppStorage("singularity.mute") private var muted = false
    @AppStorage("gravity.travel") private var travel = 1.0
    @State private var flight:FridayFlight?
    @State private var lastTick = 0.0
    @State private var dragStart:CGPoint?
    @State private var ripple = false
    @State private var bubbleSize = CGSize(width:260,height:120)
    @State private var review:Task<Void,Never>?
    private var diameter:CGFloat { min(80,max(30,size)) }
    private var enabled:Bool { moving && !still && !voiceOver && !sleeping && !focus && roam && owner.keyboard > 2000 }
    @AppStorage("presence.still") private var still = false
    private func saved(_ b:CGRect) -> CGPoint {
        CGPoint(x:b.minX+b.width*x,y:b.minY+b.height*y)
    }
    var body:some View {
        let bottom = owner.expanded ? min(screen.maxY-112,owner.keyboard-84) : screen.maxY
        let inset:CGFloat = settings ? 134 : (owner.expanded ? 55 : 0)
        let safe = screen.insetBy(dx:0,dy:min(inset,screen.height/3))
        let bounds = SingularityPolicy.bounds(safe,diameter:diameter,keyboard:min(owner.keyboard,bottom))
        let docking = owner.keyboardReply || owner.reviewMessage != nil
        let dock = CGPoint(x:screen.midX,y:min(screen.maxY,owner.keyboard)-215-diameter/2)
        let center = SingularityPolicy.clamp(docking ? dock : (flight?.position ?? saved(bounds)),bounds)
        companion(center,bounds)
            .onChange(of:bounds,initial:true) { _,b in
                let pos = flight?.position ?? owner.gravity.lastPosition ?? saved(b)
                store(FridayFlight(SingularityPolicy.clamp(pos,b)))
                plan(b,.keyboard)
            }
            .onChange(of:owner.area) { _,_ in
                owner.lastInteraction = Date()
                plan(bounds,.workspace)
            }
            .onChange(of:owner.reset) { _,_ in store(FridayFlight(saved(bounds)));plan(bounds,.interaction) }
            .onChange(of:owner.attention) { _,_ in plan(bounds,.guidance) }
            .onChange(of:owner.approach) { _,_ in plan(bounds,.conversation) }
            .onChange(of:enabled) { _,_ in plan(bounds,.clearance) }
            .onChange(of:docking || !owner.text.isEmpty) { _,_ in plan(bounds,.conversation) }
            .onReceive(owner.gravity.changes) { _ in plan(bounds,.clearance) }
            .onDisappear { review?.cancel() }
            .background { motionClock() }
    }

    private func motionClock() -> some View {
        TimelineView(.animation(minimumInterval:lowPower ? 1.0/24 : 1.0/60,
                                 paused:flight?.moving != true || !enabled || dragStart != nil)) { tick in
            Color.clear.onChange(of:tick.date) { _,_ in
                guard enabled,dragStart == nil,var current = flight,current.moving else { return }
                let now = ProcessInfo.processInfo.systemUptime
                current.step(now-lastTick,rate:travel)
                lastTick = now
                store(current)
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func store(_ current:FridayFlight) {
        flight = current
        owner.gravity.lastPosition = current.position
    }

    // Geometry changes may arrive in bursts while scrolling. Stop immediately,
    // inspect the window once after it settles, then sleep until another event.
    private func plan(_ b:CGRect,_ reason:FridayFlight.Purpose) {
        review?.cancel()
        guard dragStart == nil else { return }
        if let f = flight,f.moving { store(FridayFlight(f.position)) }
        guard !owner.keyboardReply,owner.reviewMessage == nil,owner.text.isEmpty else { return }
        review = Task { @MainActor in
            do { try await Task.sleep(for:.milliseconds(160)) } catch { return }
            guard !Task.isCancelled,owner.phase == .active,dragStart == nil,var f = flight else { return }
            let point = f.position
            let guide = owner.attention?.frame
            var walls = owner.obstacles().filter { $0.intersects(screen) }
            if let guide { walls.append(guide) }
            let cards = owner.gravity.surfaces.values.filter { $0.intersects(screen) && $0.width < screen.width && $0.height < screen.height/2 }
            let canMove = enabled && owner.manualUntil <= Date() &&
                ProcessInfo.processInfo.systemUptime >= owner.gravity.interactingUntil && FocusClock.shared.model.session == nil
            let desired:CGPoint
            let purpose:FridayFlight.Purpose
            if canMove,let guide {
                desired = SingularityPolicy.beside(guide,from:point,in:b,diameter:diameter,avoiding:walls)
                purpose = .guidance
            } else if canMove && owner.approach {
                desired = CGPoint(x:point.x < b.midX ? b.minX : b.maxX,y:b.midY)
                purpose = .conversation
            } else {
                desired = point
                purpose = reason
            }
            let goal = SingularityPolicy.place(desired,within:b,diameter:diameter,avoiding:walls+cards)
            let margin = max(44,diameter)/2+4
            guard goal != point,!walls.contains(where:{$0.insetBy(dx:-margin,dy:-margin).contains(goal)}) else { return }
            if !canMove {
                if let guide,guide.insetBy(dx:-margin,dy:-margin).contains(point) { store(FridayFlight(goal)) }
                return
            }
            f.request(goal,reason:purpose,bounds:b,diameter:diameter,avoiding:walls+cards)
            if f.moving {
                lastTick = ProcessInfo.processInfo.systemUptime
                store(f)
            }
        }
    }

    private func companion(_ center:CGPoint,_ bounds:CGRect) -> some View {
        let showBubble = !owner.keyboardReply && owner.reviewMessage == nil && !owner.text.isEmpty && (!muted || owner.direct) && owner.keyboard > 2000
        let available = CGRect(x:screen.minX+8,y:screen.minY+6,width:screen.width-16,
                                       height:max(110,min(owner.keyboard,screen.maxY)-screen.minY-12))
        let anchor = SingularityPolicy.bubble(center:center,size:bubbleSize,screen:available,diameter:diameter,avoid:owner.attention?.frame ?? .zero)
        let message = CGRect(x:anchor.x-bubbleSize.width/2,y:anchor.y-bubbleSize.height/2,
                             width:bubbleSize.width,height:bubbleSize.height)
        let layout = SingularityPolicy.CompanionLayout(center:center,diameter:diameter,message:showBubble ? message : nil)
        let region = FridayTouchRegion(center:CGPoint(x:layout.body.midX,y:layout.body.midY),
                                       diameter:diameter,bubble:layout.dialogue)
        return ZStack(alignment:.topLeading) {
            if let card = layout.dialogue,moving,!voiceOver {
                Path { line in
                    let a = CGPoint(x:layout.body.midX,y:layout.body.midY)
                    let b = CGPoint(x:min(card.maxX,max(card.minX,a.x)),y:min(card.maxY,max(card.minY,a.y)))
                    line.move(to:a);line.addLine(to:b)
                }.stroke(Color.accentColor.opacity(0.38),lineWidth:1)
                    .allowsHitTesting(false).accessibilityHidden(true)
            }
            orb(center,bounds)
                .offset(x:layout.body.minX,y:layout.body.minY)
            if let card = layout.dialogue {
                FridayBubble(owner:owner,identity:owner.burst,offset:CGSize(width:center.x-anchor.x,height:center.y-anchor.y),
                             size:bubbleSize,diameter:diameter,moving:moving && !voiceOver,lowPower:lowPower)
                    .id(owner.burst)
                    .frame(width:min(258,available.width))
                    .fixedSize(horizontal:false,vertical:true)
                    .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { owner.bubbleFrame = $0 }
                    .onDisappear { owner.bubbleFrame = .zero }
                    .background(GeometryReader { geometry in
                        Color.clear.onChange(of:geometry.size,initial:true) { _,v in bubbleSize = v }
                    }.allowsHitTesting(false))
                    .privacySensitive()
                    .offset(x:card.minX,y:card.minY)
                    .transition(.identity)
            }
        }
        .frame(width:layout.frame.width,height:layout.frame.height,alignment:.topLeading)
        .contentShape(.interaction,region)
        .offset(x:layout.frame.minX-screen.minX,y:layout.frame.minY-screen.minY)
    }

    private func orb(_ center:CGPoint,_ bounds:CGRect) -> some View {
        // Only the circular body contributes layout. The field and message
        // draw relative to it without a transparent window-sized sibling.
        ZStack {
            LivingOrb(owner:owner,diameter:diameter,moving:moving && !voiceOver && !sleeping,lowPower:lowPower,velocity:flight?.velocity ?? .zero,
                      pointing:owner.attention.map { CGPoint(x:$0.frame.midX-center.x,y:$0.frame.midY-center.y) },
                      transport:dragStart == nil ? (flight?.compression ?? 0) : 1)
                .opacity(vortex ? 0 : 1)
                .scaleEffect(vortex ? 0.04 : 1)
                .allowsHitTesting(false).accessibilityHidden(true)
            if moving && !voiceOver && !still {
                Circle().stroke(.orange.opacity(ripple ? 0 : 0.65),lineWidth:ripple ? 1 : 0)
                    .scaleEffect(ripple ? 1.5 : 0.65).allowsHitTesting(false).accessibilityHidden(true)
                    .onChange(of:owner.touchPulse) { _,_ in
                        ripple = false
                        withAnimation(.easeOut(duration:0.46)) { ripple = true }
                    }
            }
            if !owner.keyboardReply && owner.reviewMessage == nil {
                FridayTouch(owner:owner,diameter:diameter,status:owner.presentation(voice).rawValue) { offset,finished in
                    drag(center,bounds,offset:offset,finished:finished)
                }.frame(width:diameter,height:diameter).contentShape(Circle())
            }
        }
            .frame(width:diameter,height:diameter)
            .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { owner.orbFrame = $0 }
            .onDisappear { owner.orbFrame = .zero }
    }

    private func drag(_ center:CGPoint,_ b:CGRect,offset:CGPoint,finished:Bool) {
        review?.cancel()
        if dragStart == nil { dragStart = center; owner.react(.following) }
        let p = dragStart ?? center
        let destination = SingularityPolicy.clamp(CGPoint(x:p.x+offset.x,y:p.y+offset.y),b)
        store(FridayFlight(destination))
        guard finished else { return }
        dragStart = nil
        let free = SingularityPolicy.place(destination,within:b,diameter:diameter,avoiding:owner.obstacles())
        store(FridayFlight(free))
        let saved = flight?.position ?? center
        x = (saved.x-b.minX)/max(1,b.width)
        y = (saved.y-b.minY)/max(1,b.height)
        owner.lastInteraction = Date()
        owner.manualUntil = Date().addingTimeInterval(1.2)

    }
}
