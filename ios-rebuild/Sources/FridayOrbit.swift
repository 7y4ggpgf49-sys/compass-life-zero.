import SwiftUI

// One session supplies every host. A presented editor covers the root so
// only the frontmost host draws and accepts touches.
private struct OrbitKey:EnvironmentKey {
    static let defaultValue:LivingFriday? = nil
}
extension EnvironmentValues {
    var orbitSession:LivingFriday? {
        get { self[OrbitKey.self] }
        set { self[OrbitKey.self] = newValue }
    }
}

struct OrbitComposer:View {
    @ObservedObject var owner:LivingFriday
    @FocusState private var writing:Bool
    @EnvironmentObject private var voice:CompassVoice
    @Environment(\.accessibilityReduceMotion) private var reduce
    @AppStorage("compass.motion") private var motion = true
    @State private var frame = CGRect.zero
    @State private var progress = 0.0
    @State private var target = CGPoint.zero
    @State private var sending = false
    @AppStorage("gravity.strength") private var strength = 0.8
    @AppStorage("gravity.density") private var density = 0.7
    private var canSend:Bool {
        !owner.orbitDraft.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty &&
        owner.orbitDraft.utf16.count <= 2000 && !sending && !owner.busy && !owner.inConversation
    }
    var body:some View {
        VStack(spacing:6) {
            if let question = owner.reviewMessage {
                ScrollView { Text(verbatim:question).frame(maxWidth:.infinity,alignment:.leading) }
                    .frame(maxHeight:130)
                HStack {
                    Button("Cancel",role:.cancel) { owner.submitOrbit("Cancel") }
                    Button("Confirm") { owner.submitOrbit("Confirm") }.compassAction()
                }.disabled(owner.busy)
            } else {
                if !owner.text.isEmpty {
                    Text(verbatim:owner.text).lineLimit(2).font(.footnote).foregroundStyle(.secondary)
                }
                if sending {
                    Text(verbatim:owner.orbitDraft).lineLimit(4)
                        .frame(maxWidth:.infinity,minHeight:44)
                        .modifier(BubbleLens(progress:progress,
                            offset:CGSize(width:target.x-frame.midX,height:target.y-frame.midY),
                            size:frame.size,diameter:owner.orbFrame.width,gravity:strength,
                            count:FridayBubblePolicy.particles(density:density,conserve:ProcessInfo.processInfo.isLowPowerModeEnabled)))
                } else {
                    TextField("Ask Friday",text:$owner.orbitDraft,axis:.vertical)
                        .textFieldStyle(.plain).lineLimit(1...4).focused($writing)
                        .accessibilityIdentifier("orbit.input")
                        .padding(.horizontal,8).frame(minHeight:40)
                        .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { frame = $0 }
                }
                if owner.draftSaveFailed { Text("Could not save this draft.").font(.caption) }
                if owner.orbitDraft.utf16.count > 2000 { Text("Shorten to 2,000 characters.").font(.caption) }
                HStack(spacing:14) {
                    Button("Cancel") {
                        writing = false
                        if owner.inConversation { owner.voiceStop = UUID() }
                        owner.keyboardReply = false
                        if owner.text.isEmpty { owner.direct = false }
                        owner.lastInteraction = Date()
                    }.accessibilityIdentifier("orbit.cancel")
                    Spacer()
                    Button {
                        writing = false
                        owner.orbitMic = UUID()
                    } label: {
                        Image(systemName:owner.inConversation ? "stop.fill" : "mic.fill").frame(width:44,height:44)
                    }.accessibilityLabel(owner.inConversation ? "Stop dictation" : "Dictate reply")
                    Button {
                        target = CGPoint(x:owner.orbFrame.midX,y:owner.orbFrame.midY)
                        sending = true
                    } label: {
                        Label("Send",systemImage:"arrow.up.circle.fill").frame(minHeight:44)
                    }.disabled(!canSend).accessibilityIdentifier("orbit.send")
                }.disabled(sending)
            }
        }.padding(12).frame(maxWidth:410)
            .compassCard(25,refract:true)
            .padding(.horizontal,12).padding(.bottom,8)
            .privacySensitive()
            .task {
                guard owner.reviewMessage == nil else { return }
                do { try await Task.sleep(for:.milliseconds(180)) } catch { return }
                writing = true
            }
            .task(id:sending) {
                guard sending else { return }
                if !reduce && motion && FridayGravity.supported && !frame.isEmpty {
                    owner.absorbing = true
                    defer { owner.absorbing = false }
                    withAnimation(.easeIn(duration:0.55)) { progress = 1 }
                    do { try await Task.sleep(for:.milliseconds(560)) } catch { return }
                }
                guard owner.phase == .active,owner.keyboardReply,!Task.isCancelled else { sending = false; return }
                writing = false
                owner.submitOrbit(owner.orbitDraft)
            }
    }
}

struct OrbitHost:ViewModifier {
    @ObservedObject var owner:LivingFriday
    var settings = false
    var modal:UUID?
    @AppStorage("recovery.pause.effects") private var paused = false
    @State private var frame = CGRect.zero
    @AppStorage("friday.bar") private var enabled = true
    @Environment(\.accessibilityReduceMotion) private var reduced
    @AppStorage("compass.motion") private var motion = true
    func body(content:Content) -> some View {
        content.environment(\.orbitSession,owner).environment(\.fridayGravity,owner.gravity)
            .onGeometryChange(for:CGRect.self) { $0.frame(in:.global) } action: { frame = $0 }
            .overlay(alignment:.topLeading) {
                if !frame.isEmpty && !paused {
                    if modal == nil {
                        FridayLivingLayer(owner:owner,settings:settings,screen:frame)
                    } else if owner.modalHosts.last == modal && owner.awake && enabled && owner.hiddenUntil == nil {
                        SingularityField(owner:owner,moving:motion && !reduced && owner.phase == .active,
                            lowPower:ProcessInfo.processInfo.isLowPowerModeEnabled,settings:false,screen:frame,vortex:false)
                            .sheet(isPresented:$owner.menu) { FridayQuickPanel(owner:owner) }
                    }
                }
            }
            .overlay(alignment:.bottom) {
                if owner.modalHosts.last == modal && enabled && owner.awake && owner.phase == .active &&
                    (owner.keyboardReply || owner.reviewMessage != nil) {
                    OrbitComposer(owner:owner).id(owner.reviewMessage != nil)
                }
            }
    }
}

private struct OrbitSheet:ViewModifier {
    @Environment(\.orbitSession) private var owner
    @State private var id = UUID()
    func body(content:Content) -> some View {
        if let owner {
            content.modifier(OrbitHost(owner:owner,modal:id))
                .onAppear { if !owner.modalHosts.contains(id) { owner.modalHosts.append(id) } }
                .onDisappear { owner.modalHosts.removeAll { $0 == id } }
        } else { content }
    }
}

extension View {
    func orbitSheet<V:View>(isPresented:Binding<Bool>,onDismiss:(()->Void)? = nil,
                            @ViewBuilder content:@escaping () -> V) -> some View {
        sheet(isPresented:isPresented,onDismiss:onDismiss) { content().modifier(OrbitSheet()) }
    }
    func orbitSheet<I:Identifiable,V:View>(item:Binding<I?>,onDismiss:(()->Void)? = nil,
                                         @ViewBuilder content:@escaping (I) -> V) -> some View {
        sheet(item:item,onDismiss:onDismiss) { item in content(item).modifier(OrbitSheet()) }
    }
}
