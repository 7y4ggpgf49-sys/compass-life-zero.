import SwiftUI
import SwiftData
import UIKit
import Combine

struct FridayLivingLayer:View {
    @ObservedObject var owner:LivingFriday
    let settings:Bool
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
        Color.clear.frame(width:0,height:0).allowsHitTesting(false).accessibilityHidden(true)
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
        if !owner.direct { owner.text = "" }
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
