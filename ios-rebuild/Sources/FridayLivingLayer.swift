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
            if visible && owner.hiddenUntil == nil {
                SingularityField(owner:owner,moving:moving && !owner.menu,lowPower:lowPower)
                    .allowsHitTesting(!owner.menu)
                    .ignoresSafeArea(.keyboard)
                    .transition(.scale(scale:0.8).combined(with:.opacity))
            }
        }
        .frame(maxWidth:.infinity,maxHeight:.infinity)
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
    private func stopInitiative() {
        if proactive != nil { proactive?.cancel(); proactive = nil; voice.stop() }
        owner.text = ""
    }
    private func promptIfAppropriate() {
        guard visible,!owner.expanded,!owner.menu,owner.hiddenUntil == nil,!owner.busy,!muted,!sleeping,!focus,
              !voice.speaking,!voice.listening,owner.text.isEmpty,owner.keyboard > 2000,
              Date().timeIntervalSince(owner.lastInteraction) > 15,FocusClock.shared.model.session == nil,
              FridayPersonality.allowsInitiative,owner.window?.rootViewController?.presentedViewController == nil else { return }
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

struct LivingOrb:View {
    @ObservedObject var owner:LivingFriday
    let diameter:CGFloat
    let moving:Bool
    let lowPower:Bool
    @AppStorage("gravity.audio") private var audio = true
    @EnvironmentObject private var voice:CompassVoice
    @AppStorage("singularity.sleep") private var sleeping = false
    var body:some View {
        let mood = SingularityPolicy.mood(listening:voice.listening,speaking:voice.speaking,busy:owner.busy,working:owner.action,sleeping:sleeping,event:owner.event)
        let level = audio && (voice.listening || voice.speaking) ? Double(voice.levels.last ?? 0) : 0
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
    @AppStorage("singularity.diameter") private var size = 48.0
    @AppStorage("singularity.roam") private var roam = true
    @AppStorage("singularity.x") private var x = 0.97
    @AppStorage("singularity.y") private var y = 0.10
    @AppStorage("singularity.sleep") private var sleeping = false
    @AppStorage("singularity.focus") private var focus = false
    @AppStorage("singularity.mute") private var muted = false
    @AppStorage("gravity.strength") private var strength = 0.8
    @AppStorage("gravity.radius") private var reach = 110.0
    @AppStorage("gravity.travel") private var travel = 1.0
    @AppStorage("gravity.density") private var density = 0.7
    @State private var flight:FridayFlight?
    @State private var lastTick = 0.0
    @State private var nextReview = 0.0
    @State private var dragStart:CGPoint?
    @State private var bubbleSize = CGSize(width:260,height:120)
    @State private var nextExplore = 0.0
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
            let bottom = owner.expanded ? min(screen.maxY-112,owner.keyboard-84) : screen.maxY
            let safe = owner.expanded ? screen.insetBy(dx:0,dy:min(55,screen.height/8)) : screen
            let bounds = SingularityPolicy.bounds(safe,diameter:diameter,keyboard:min(owner.keyboard,bottom))
            let center = SingularityPolicy.clamp(flight?.position ?? saved(bounds),bounds)
            let origin = screen.origin
            ZStack(alignment:.topLeading) {
                if enabled && FridayGravity.supported && density > 0 {
                    InfallField(radius:radius,diameter:diameter,density:density)
                        .position(x:center.x-origin.x,y:center.y-origin.y)
                }
                LivingOrb(owner:owner,diameter:diameter,moving:moving && !voiceOver && !sleeping,lowPower:lowPower)
                    .contentShape(Circle())
                    .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { owner.orbFrame = $0 }
                    .onDisappear { owner.orbFrame = .zero }
                    .gesture(drag(center,bounds))
                    .simultaneousGesture(taps)
                    .onLongPressGesture(minimumDuration:0.48) { owner.menu = true }
                    .accessibilityIdentifier("friday.orb")
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction(named:"Start or stop listening") { owner.listen() }
                    .accessibilityAction(named:"Quick commands") { owner.menu = true }
                    .accessibilityAction { owner.open() }
                    .position(x:center.x-origin.x,y:center.y-origin.y)
                if !owner.text.isEmpty && !muted {
                    let available = CGRect(x:screen.minX+8,y:screen.minY+6,width:screen.width-16,
                                           height:max(110,min(owner.keyboard,screen.maxY)-screen.minY-12))
                    let anchor = SingularityPolicy.bubble(center:center,size:bubbleSize,screen:available,diameter:diameter)
                    bubble.frame(width:min(292,available.width))
                        .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { owner.bubbleFrame = $0 }
                        .onDisappear { owner.bubbleFrame = .zero }
                        .background(GeometryReader { geometry in
                            Color.clear.onChange(of:geometry.size,initial:true) { _,v in bubbleSize = v }
                        })
                        .overlay { SingularityBurst(moving:moving && !lowPower).id(owner.burst).allowsHitTesting(false) }
                        .position(x:anchor.x-origin.x,y:anchor.y-origin.y)
                        .transition(.scale(scale:0.65).combined(with:.opacity))
                }
            }
            .frame(width:screen.width,height:screen.height,alignment:.topLeading)
            .animation(moving ? .easeOut(duration:0.25) : nil,value:owner.text.isEmpty)
            .onChange(of:bounds,initial:true) { _,b in
                let start = flight?.position ?? owner.gravity.lastPosition ?? saved(b)
                let p = SingularityPolicy.clamp(start,b)
                flight = FridayFlight(p)
                settle(p,in:b,animate:false)
                refreshLens()
            }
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
            .onChange(of:strength) { _,_ in refreshLens() }
            .onChange(of:radius) { _,_ in refreshLens() }
            .onDisappear { owner.gravity.frames.send(nil) }
            .onReceive(owner.gravity.touches) { p in
                guard enabled,!pinned,dragStart == nil else { return }
                let dx = center.x-p.x, dy = center.y-p.y
                let d = hypot(dx,dy)
                guard d > diameter/2, d < radius*1.35 else { return }
                owner.react(.curiosity)
                settle(CGPoint(x:center.x+dx*85/d,y:center.y+dy*85/d),in:bounds,animate:true)
                nextExplore = uptime+2
            }
            .background {
                TimelineView(.animation(minimumInterval:1.0/60,paused:!enabled)) { tick in
                    Color.clear.allowsHitTesting(false)
                        .onChange(of:tick.date) { _,_ in advance(bounds) }
                }
            }
        }
    }
    private var uptime:Double { ProcessInfo.processInfo.systemUptime }
    private var enabled:Bool { moving && !lowPower && !voiceOver && !sleeping && !focus && owner.keyboard > 2000 }
    private var radius:CGFloat { CGFloat(min(175,max(60,reach))) }
    private func refreshLens() {
        guard let f = flight else { return }
        owner.gravity.lastPosition = f.position
        guard enabled, FridayGravity.supported, strength > 0 else {
            if owner.gravity.frames.value != nil { owner.gravity.frames.send(nil) }
            return
        }
        let motion = min(1,f.speed/130)
        let frame = FridayGravity.Frame(center:f.position,radius:radius,strength:CGFloat(min(1.5,strength)),
                                        motion:motion,phase:motion == 0 ? 0 : CGFloat(uptime.truncatingRemainder(dividingBy:Double.pi))*8)
        if owner.gravity.frames.value != frame { owner.gravity.frames.send(frame) }
    }
    private func advance(_ b:CGRect) {
        guard enabled,dragStart == nil,var f = flight else { return }
        let now = uptime
        if now < nextReview && f.orbit == nil && f.velocity == .zero && f.position == f.target { return }
        if now >= nextReview {
            nextReview = now + 0.65
            let avoid = owner.obstacles()
            let mid = f.position
            let safe = SingularityPolicy.place(mid,within:b,diameter:diameter,avoiding:avoid)
            if !roam || pinned {
                f.steer(safe)
            } else if now >= nextExplore || (f.speed < 30 && safe != mid) {
                let elements = owner.gravity.surfaces.values.filter { b.contains(CGPoint(x:$0.midX,y:$0.midY)) }
                let mode = Int.random(in:0..<8)
                if let anchor = elements.randomElement(),mode == 0 {
                    let pivot = CGPoint(x:anchor.midX,y:anchor.midY)
                    f.orbit = pivot
                    f.angle = atan2(mid.y-pivot.y,mid.x-pivot.x)
                    f.clockwise = Bool.random() ? 1 : -1
                    nextExplore = now + Double.random(in:2.6...4.8)
                    owner.react(.observing)
                } else {
                    var goal = CGPoint(x:CGFloat.random(in:b.minX...b.maxX),y:CGFloat.random(in:b.minY...b.maxY))
                    if mode <= 2 {
                        goal.x = Bool.random() ? b.minX : b.maxX
                        goal.y = Bool.random() ? b.minY : b.maxY
                    } else if safe != mid { goal = safe }
                    f.steer(SingularityPolicy.place(goal,within:b,diameter:diameter,avoiding:avoid))
                    nextExplore = now + Double.random(in:3.2...7.8)/max(0.5,travel)
                    if !owner.busy { owner.react(.curiosity) }
                }
            }
            if owner.expanded && (voice.speaking || owner.busy),roam,let message = owner.gravity.latestMessage,
               message.intersects(b) {
                let edge = message.midX < b.midX ? message.maxX+diameter : message.minX-diameter
                let near = CGPoint(x:edge,y:message.midY)
                f.steer(SingularityPolicy.place(near,within:b,diameter:diameter,avoiding:avoid))
            }
        }
        f.step(now-lastTick,bounds:b,rate:CGFloat(travel))
        lastTick = now
        flight = f
        refreshLens()
    }
    private func settle(_ goal:CGPoint,in b:CGRect,animate:Bool) {
        let target = SingularityPolicy.place(goal,within:b,diameter:diameter,avoiding:owner.obstacles())
        if animate && enabled { flight?.steer(target) }
        else { flight = FridayFlight(target) }
        refreshLens()
    }
    private func drag(_ center:CGPoint,_ b:CGRect) -> some Gesture {
        DragGesture(minimumDistance:6,coordinateSpace:.global)
            .onChanged { value in
                if dragStart == nil { dragStart = center }
                let p = dragStart ?? center
                let destination = SingularityPolicy.clamp(CGPoint(x:p.x+value.translation.width,y:p.y+value.translation.height),b)
                flight = FridayFlight(destination)
                refreshLens()
                owner.react(.following)
            }
            .onEnded { _ in
                dragStart = nil
                settle(flight?.position ?? center,in:b,animate:moving)
                let p = flight?.position ?? center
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
            case .second: if owner.expanded { owner.listen() } else { owner.open() }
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

private struct InfallField:View {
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
