import SwiftUI
import SwiftData
import UIKit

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
    private var moving:Bool { motion && !reduced && owner.phase == .active }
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
            if !owner.busy && !owner.expanded && !owner.approach { owner.react(.celebrating,seconds:1.6) }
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
        .onChange(of:owner.area) { _,_ in nextReview = Date().addingTimeInterval(3) }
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
    @AppStorage("gravity.audio") private var audio = true
    @AppStorage("gravity.voiceGain") private var voiceGain = 1.0
    @EnvironmentObject private var voice:CompassVoice
    @AppStorage("singularity.sleep") private var sleeping = false
    var body:some View {
        let mood = SingularityPolicy.mood(listening:voice.listening,speaking:voice.speaking,busy:owner.busy,working:owner.action,sleeping:sleeping,event:owner.event,research:owner.consultingResearcher,approval:owner.reviewMessage != nil)
        let level = audio && (voice.listening || voice.speaking) ? min(1,Double(voice.levels.last ?? 0)*voiceGain) : 0
        SingularityRenderer(diameter:diameter,state:mood,amplitude:level,moving:moving,lowPower:lowPower,absorbing:owner.absorbing || owner.sweeping)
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
    @AppStorage("gravity.distort") private var distort = true
    @AppStorage("gravity.strength") private var strength = 0.8
    @AppStorage("gravity.radius") private var reach = 110.0
    @AppStorage("gravity.travel") private var travel = 1.0
    @AppStorage("gravity.density") private var density = 0.7
    @State private var flight:FridayFlight?
    @State private var destination:CGPoint?
    @State private var lastTick = 0.0
    @State private var nextReview = 0.0
    @State private var dragStart:CGPoint?
    @State private var bubbleSize = CGSize(width:260,height:120)
    @State private var nextExplore = 0.0
    private var diameter:CGFloat { min(80,max(30,size)) }
    private var pinned:Bool {
        sleeping || focus || !moving || voiceOver || !roam ||
        owner.keyboardReply || owner.reviewMessage != nil || voice.listening || voice.speaking || owner.busy || !owner.text.isEmpty ||
        FocusClock.shared.model.session != nil || owner.manualUntil > Date()
    }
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
                let start = flight?.position ?? owner.gravity.lastPosition ?? saved(b)
                let p = SingularityPolicy.clamp(start,b)
                if var current = flight, enabled {
                    current.position = p
                    current.target = SingularityPolicy.clamp(current.target,b)
                    flight = current
                } else { settle(p,in:b,animate:false) }
                destination = nil
                nextReview = 0
                refreshLens()
            }
            .onChange(of:roam) { _,active in
                if !active { flight?.park(in:bounds) }
                destination = nil
                nextReview = 0
                nextExplore = 0
                lastTick = uptime
                refreshLens()
            }
            .onChange(of:docking) { _,_ in refreshLens() }
            .onChange(of:owner.reset) { _,_ in settle(saved(bounds),in:bounds,animate:false) }
            .onChange(of:owner.area) { _,_ in
                owner.lastInteraction = Date()
                nextReview = 0
                nextExplore = 0
            }
            .onChange(of:enabled) { _,v in
                if !v { owner.gravity.frames.send(nil) }
                else { refreshLens() }
            }
            .onChange(of:owner.sweeping) { _,_ in refreshLens() }
            .onChange(of:owner.absorbing) { _,_ in refreshLens() }
            .onChange(of:owner.text.isEmpty) { _,empty in
                if empty { nextExplore = 0; nextReview = 0; lastTick = uptime }
                else { destination = nil; flight?.park(in:bounds) }
            }
            .onChange(of:distort) { _,_ in refreshLens() }
            .onChange(of:strength) { _,_ in refreshLens() }
            .onChange(of:radius) { _,_ in refreshLens() }
            .onDisappear { owner.gravity.frames.send(nil) }
            .background { motionClock(bounds) }
    }

    private func motionClock(_ bounds:CGRect) -> some View {
        let resting = flight?.velocity == .zero && flight?.orbit == nil && flight?.target == flight?.position
        let interval:TimeInterval = resting ? 0.1 : (lowPower ? 0.05 : 1.0/60.0)
        let running = enabled && roam && owner.text.isEmpty && !owner.keyboardReply && owner.reviewMessage == nil
        return TimelineView(.animation(minimumInterval:interval,paused:!running)) { tick in
            Color.clear.onChange(of:tick.date) { _,_ in advance(bounds) }
        }
        .task(id:running ? bounds : CGRect.null) {
            guard running else { return }
            // SwiftUI can suspend a resting timeline. Resume it without adding a second display link.
            while !Task.isCancelled {
                do { try await Task.sleep(for:.milliseconds(800)) } catch { return }
                guard !Task.isCancelled,owner.phase == .active else { return }
                if uptime-lastTick >= 0.75 { advance(bounds) }
            }
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    private func companion(_ center:CGPoint,_ bounds:CGRect) -> some View {
        let showBubble = !owner.keyboardReply && owner.reviewMessage == nil && !owner.text.isEmpty && (!muted || owner.direct) && owner.keyboard > 2000
        let available = CGRect(x:screen.minX+8,y:screen.minY+6,width:screen.width-16,
                                       height:max(110,min(owner.keyboard,screen.maxY)-screen.minY-12))
        let anchor = SingularityPolicy.bubble(center:center,size:bubbleSize,screen:available,diameter:diameter)
        let message = CGRect(x:anchor.x-bubbleSize.width/2,y:anchor.y-bubbleSize.height/2,
                             width:bubbleSize.width,height:bubbleSize.height)
        let layout = SingularityPolicy.CompanionLayout(center:center,diameter:diameter,message:showBubble ? message : nil)
        let region = FridayTouchRegion(center:CGPoint(x:layout.body.midX,y:layout.body.midY),
                                       diameter:diameter,bubble:layout.dialogue)
        return ZStack(alignment:.topLeading) {
            orb(center,bounds)
                .offset(x:layout.body.minX,y:layout.body.minY)
            if let card = layout.dialogue {
                FridayBubble(owner:owner,identity:owner.burst,offset:CGSize(width:center.x-anchor.x,height:center.y-anchor.y),
                             size:bubbleSize,diameter:diameter,moving:moving && !voiceOver,lowPower:lowPower)
                    .id(owner.burst)
                    .frame(width:min(292,available.width))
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
            LivingOrb(owner:owner,diameter:diameter,moving:moving && !voiceOver && !sleeping,lowPower:lowPower)
                .rotationEffect(.degrees(vortex ? -540 : 0))
                .scaleEffect(vortex ? 0.04 : 1)
                .allowsHitTesting(false).accessibilityHidden(true)
            if !owner.keyboardReply && owner.reviewMessage == nil {
                FridayTouch(owner:owner,diameter:diameter) { offset,finished in
                    drag(center,bounds,offset:offset,finished:finished)
                }.frame(width:diameter,height:diameter).contentShape(Circle())
            }
        }
            .frame(width:diameter,height:diameter)
            .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { owner.orbFrame = $0 }
            .onDisappear { owner.orbFrame = .zero }
            .background {
                if enabled && !lowPower && FridayGravity.supported && density > 0 {
                    InfallField(radius:radius,diameter:diameter,density:vortex ? 1 : density)
                        .rotationEffect(.degrees(vortex ? -260 : 0))
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
            }
    }

    private var uptime:Double { ProcessInfo.processInfo.systemUptime }
    private var enabled:Bool { moving && !voiceOver && !sleeping && !focus && owner.keyboard > 2000 }
    private var radius:CGFloat { CGFloat(min(180,max(60,reach))) }
    private func refreshLens() {
        guard let f = flight else { return }
        owner.gravity.lastPosition = f.position
        guard enabled, !owner.keyboardReply, owner.reviewMessage == nil, distort, FridayGravity.supported, strength > 0 else {
            if owner.gravity.frames.value != nil { owner.gravity.frames.send(nil) }
            return
        }
        let motion = min(1,f.speed/130)
        let controlScale = settings || uptime < owner.gravity.interactingUntil ? 0.16 : 1.0
        let frame = FridayGravity.Frame(center:f.position,radius:radius,strength:CGFloat(min(1.5,strength*(owner.absorbing || owner.sweeping ? 1.75 : 1))*controlScale),
                                        motion:motion,phase:CGFloat(uptime.truncatingRemainder(dividingBy:Double.pi))*8)
        if owner.gravity.frames.value != frame { owner.gravity.frames.send(frame) }
    }
    private func advance(_ b:CGRect) {
        guard enabled,roam,owner.text.isEmpty,!owner.keyboardReply,owner.reviewMessage == nil,dragStart == nil,var f = flight else { return }
        let now = uptime
        if now < nextReview && f.orbit == nil && f.velocity == .zero && f.position == f.target {
            return
        }
        if now >= nextReview {
            nextReview = now + 0.32
            let avoid = owner.obstacles()
            let mid = f.position
            let safe = SingularityPolicy.place(mid,within:b,diameter:diameter,avoiding:avoid)
            let interacting = now < owner.gravity.interactingUntil
            if owner.approach && roam && !interacting && owner.manualUntil <= Date() {
                let edge = mid.x < b.midX ? b.minX : b.maxX
                destination = SingularityPolicy.place(CGPoint(x:edge,y:b.midY),within:b,diameter:diameter,avoiding:avoid)
            } else if !roam || pinned || interacting {
                destination = nil
                if safe != mid || f.orbit != nil || f.target != mid { f.steer(safe) }
            } else if now >= nextExplore || (f.speed < 30 && safe != mid) {
                let elements = owner.gravity.surfaces.values.filter { rect in
                    b.contains(CGPoint(x:rect.midX,y:rect.midY)) && !avoid.contains(rect)
                }
                let mode = Int.random(in:0..<8)
                if let anchor = elements.randomElement(),mode == 0 {
                    let pivot = CGPoint(x:anchor.midX,y:anchor.midY)
                    destination = nil
                    f.orbit = pivot
                    f.angle = atan2(mid.y-pivot.y,mid.x-pivot.x)
                    f.clockwise = Bool.random() ? 1 : -1
                    nextExplore = now + Double.random(in:2.6...4.8)
                    owner.react(.observing)
                } else {
                    var goal = CGPoint(x:CGFloat.random(in:b.minX...b.maxX),y:CGFloat.random(in:b.minY...b.maxY))
                    if mode >= 3, let card = elements.randomElement() {
                        // Pass through rendered content, then settle clear of controls.
                        let dx = card.midX-mid.x, dy = card.midY-mid.y
                        let reach = 85/max(1,hypot(dx,dy))
                        goal = CGPoint(x:card.midX+dx*reach,y:card.midY+dy*reach)
                    } else if mode <= 2 {
                        goal.x = Bool.random() ? b.minX : b.maxX
                        goal.y = Bool.random() ? b.minY : b.maxY
                    } else if safe != mid { goal = safe }
                    destination = SingularityPolicy.place(goal,within:b,diameter:diameter,avoiding:avoid)
                    nextExplore = now + Double.random(in:1.9...4.1)/max(0.5,travel)
                    if !owner.busy { owner.react(.curiosity) }
                }
            }
            if roam && !interacting && owner.manualUntil <= Date() && !voice.listening {
                let cue:FridayGravity.Landmark?
                if voice.speaking || owner.busy { cue = .message }
                else if FocusClock.shared.model.session != nil { cue = .focus }
                else if owner.event == .warning || !owner.text.isEmpty { cue = .deadline }
                else { cue = nil }
                if let cue,let anchor = owner.gravity.visible(cue,inside:b) {
                    destination = SingularityPolicy.beside(anchor,from:mid,in:b,diameter:diameter,avoiding:avoid)
                }
            }
            if let goal = destination {
                let waypoint = SingularityPolicy.waypoint(from:mid,to:goal,in:b,diameter:diameter,avoiding:avoid)
                if !pinned && !interacting && !owner.approach && f.speed < 5 &&
                    hypot(waypoint.x-mid.x,waypoint.y-mid.y) < 5 {
                    let detour = SingularityPolicy.localLeg(from:mid,toward:goal,in:b,diameter:diameter,avoiding:avoid)
                    destination = detour
                    f.steer(detour)
                    nextExplore = now + 1.2
                } else { f.steer(waypoint) }
            } else if f.orbit != nil && safe != mid {
                f.steer(safe)
                nextExplore = now + 0.8
            }
        }
        f.step(now-lastTick,bounds:b,rate:CGFloat(travel))
        lastTick = now
        flight = f
        refreshLens()
    }
    private func settle(_ goal:CGPoint,in b:CGRect,animate:Bool) {
        let target = roam ? SingularityPolicy.place(goal,within:b,diameter:diameter,avoiding:owner.obstacles()) : SingularityPolicy.clamp(goal,b)
        if animate && enabled { flight?.steer(target) }
        else { flight = FridayFlight(target) }
        refreshLens()
    }
    private func drag(_ center:CGPoint,_ b:CGRect,offset:CGPoint,finished:Bool) {
        destination = nil
        if dragStart == nil { dragStart = center; owner.react(.following) }
        let p = dragStart ?? center
        let destination = SingularityPolicy.clamp(CGPoint(x:p.x+offset.x,y:p.y+offset.y),b)
        flight = FridayFlight(destination)
        refreshLens()
        guard finished else { return }
        dragStart = nil
        settle(destination,in:b,animate:false)
        let saved = flight?.position ?? center
        x = (saved.x-b.minX)/max(1,b.width)
        y = (saved.y-b.minY)/max(1,b.height)
        owner.lastInteraction = Date()
        owner.manualUntil = Date().addingTimeInterval(1.2)
        nextExplore = uptime+1.2
    }
}

struct InfallField:View {
    let radius,diameter:CGFloat
    let density:Double
    @State private var start = ProcessInfo.processInfo.systemUptime
    var body:some View {
        TimelineView(.animation(minimumInterval:1.0/60)) { _ in
            let t = ProcessInfo.processInfo.systemUptime-start
            Rectangle().fill(.white)
                .colorEffect(ShaderLibrary.default.fridayInfall(.boundingRect,.float(Float(t)),
                    .float(Float(diameter*0.165)),.float(Float(density)),.float(0.5)))
        }
        .frame(width:2*radius,height:2*radius)
        .allowsHitTesting(false).accessibilityHidden(true)
    }
}
