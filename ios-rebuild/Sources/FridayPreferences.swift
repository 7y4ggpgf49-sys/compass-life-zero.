import SwiftUI

struct FridayHome:View {
    @EnvironmentObject private var owner:LivingFriday
    var body:some View {
        VStack(spacing:0) {
            HStack {
                Button { owner.minimize() } label: {
                    Image(systemName:"arrow.down.right.and.arrow.up.left").frame(width:48,height:48)
                }.accessibilityLabel("Minimize Friday").accessibilityIdentifier("friday.minimize")
                Spacer()
                Button { owner.listen() } label: {
                    Capsule().fill(Atlas.gold.opacity(0.14))
                        .frame(width:76,height:44)
                        .overlay { FridayWave(live:true).frame(width:54,height:30).allowsHitTesting(false) }
                        .contentShape(Rectangle())
                }.buttonStyle(.plain).accessibilityLabel("Start or stop listening").accessibilityIdentifier("friday.voice")
                Spacer()
                Button { owner.menu = true } label: {
                    Image(systemName:"slider.horizontal.3").frame(width:48,height:48)
                }.accessibilityLabel("Quick commands").accessibilityIdentifier("friday.commands")
            }
            .padding(.horizontal).foregroundStyle(Atlas.gold)
            AssistantScreen(startContext:owner.context == nil ? nil : owner.origin,leaveOverlay:{ owner.minimize() })
        }
    }
}

struct FridayQuickPanel:View {
    @ObservedObject var owner:LivingFriday
    @AppStorage("singularity.sleep") private var sleeping = false
    @AppStorage("singularity.focus") private var focus = false
    @AppStorage("singularity.mute") private var muted = false
    @EnvironmentObject private var voice:CompassVoice
    var body:some View {
        NavigationStack {
            List {
                Section(owner.context ?? "Quick commands") {
                    ForEach(FridayRegistry.quickCommands(for:owner.context),id:\.self) { command in
                        Button(command) { submit(command) }
                    }
                    Button("List Friday commands") { submit("List Friday commands") }
                    Button("Open code editor") { submit("Open code editor") }
                }
                Section {
                    Toggle("Sleep",isOn:$sleeping)
                    Toggle("Focus",isOn:$focus)
                    Toggle("Mute bubbles",isOn:$muted)
                    if !owner.lastBubble.isEmpty {
                        Button("Reopen last bubble") {
                            muted = false
                            owner.reopenBubble()
                        }.disabled(owner.expanded)
                    }
                    Button("Hide for 15 minutes") {
                        voice.stop()
                        owner.hiddenUntil = Date().addingTimeInterval(900)
                        owner.minimize()
                    }
                    NavigationLink("Appearance and personality") { FridayPreferences() }
                    NavigationLink("Action permissions") { FridayAutonomyDesk() }
                    NavigationLink("Start Friday outside Compass") { FridayLaunchSettings() }
                    NavigationLink("Friday commands and source code") { FridayCodeDesk() }
                    NavigationLink("Command center") { CommandCenterDesk() }
                    NavigationLink("Saved conversations") { ConversationArchive() }
                }
            }.navigationTitle("Friday").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Close") { owner.menu = false } }
        }
    }
    private func submit(_ command:String) {
        owner.menu = false
        Task { @MainActor in
            try? await Task.sleep(for:.milliseconds(460))
            if owner.phase == .active && !Task.isCancelled { owner.run(command) }
        }
    }
}

struct FridayPreferences:View {
    @EnvironmentObject private var owner:LivingFriday
    @AppStorage("friday.bar") private var visible = true
    @AppStorage("singularity.diameter") private var size = 48.0
    @AppStorage("compass.motion") private var motion = true
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @AppStorage("gravity.radius") private var radius = 110.0
    @AppStorage("gravity.strength") private var strength = 0.8
    @AppStorage("gravity.density") private var density = 0.7
    @AppStorage("gravity.bubbleSpeed") private var bubbleSpeed = 1.0
    @AppStorage("gravity.disk") private var intensity = 0.82
    @AppStorage("gravity.distort") private var distort = true
    @AppStorage("gravity.voiceGain") private var gain = 1.0
    @AppStorage("gravity.travel") private var travel = 1.0
    @AppStorage("gravity.audio") private var audio = true
    @AppStorage("singularity.roam") private var roam = true
    @AppStorage("singularity.page") private var page = false
    @AppStorage("singularity.sleep") private var sleeping = false
    @AppStorage("singularity.focus") private var focus = false
    @AppStorage("singularity.mute") private var muted = false
    @AppStorage("singularity.speech") private var speech = false
    @AppStorage("singularity.x") private var x = 0.97
    @AppStorage("singularity.y") private var y = 0.10
    var body:some View {
        Form {
            Section("Living Singularity") {
                Toggle("Show Friday",isOn:$visible)
                Toggle("App animations",isOn:$motion)
                Button("Start rotation, gravity and roaming") {
                    visible = true
                    owner.hiddenUntil = nil
                    sleeping = false
                    focus = false
                    motion = true
                    distort = true
                    roam = true
                    intensity = max(0.82,intensity)
                    strength = 1
                    radius = max(110,radius)
                    density = max(0.7,density)
                    owner.manualUntil = .distantPast
                    owner.reset = UUID()
                }.disabled(reduce || voiceOver)
                if reduce { Text("iOS Reduce Motion is on. Turn it off in Accessibility → Motion to see rotation and gravity.") }
                else if voiceOver { Text("Roaming and distortion are paused for VoiceOver.") }
                else if !motion { Text("App animations are off. Turn them on to see the disk rotate.") }
                else if sleeping || focus { Text("Sleep or Focus is pausing movement. Review Interruptions below.") }
                else if !roam { Text("Exploration is off. Drag Friday to move the lens.") }
                if !distort || strength == 0 { Text("Page distortion is off. Enable it and raise gravity strength to see the pull.") }
                LabeledContent("Diameter",value:"\(Int(size)) pt")
                Slider(value:$size,in:30...80,step:1).accessibilityIdentifier("friday.diameter").accessibilityLabel("Friday diameter").accessibilityValue("\(Int(size)) points")
                Toggle("Explore open space",isOn:$roam)
                Button("Return to the upper right") {
                    visible = true; owner.hiddenUntil = nil; x = 0.97; y = 0.10; owner.reset = UUID()
                }
                Text("Tap for full conversation, double tap for voice, hold for commands or drag to move. Turn exploration off to stay near your chosen position.").font(.footnote)
            }
            Section("Bubble absorption") {
                LabeledContent("Animation duration", value: String(format:"%.2f s",FridayBubblePolicy.duration(speed:bubbleSpeed)))
                Slider(value:$bubbleSpeed,in:0.5...2,step:0.1).accessibilityLabel("Bubble animation speed")
                Text("Bubbles use the gravity strength and particle density below. Pin a message to keep reading. Hold Friday to reopen the last bubble.")
                    .font(.footnote)
            }
            Section("Gravity and motion") {
                LabeledContent("Accretion disk intensity",value:intensity.formatted(.percent))
                Slider(value:$intensity,in:0...1,step:0.05).accessibilityLabel("Accretion disk intensity")
                if FridayGravity.supported {
                    Toggle("Distort interface",isOn:$distort)
                    LabeledContent("Distortion radius",value:"\(Int(radius)) pt")
                    Slider(value:$radius,in:60...180,step:5).accessibilityLabel("Distortion radius")
                    LabeledContent("Gravity strength",value:strength.formatted(.percent))
                    Slider(value:$strength,in:0...1,step:0.05).accessibilityLabel("Gravity strength")
                } else { Text("Metal lensing is unavailable on this device. Friday uses Canvas.") }
                LabeledContent("Particle density",value:density.formatted(.percent))
                Slider(value:$density,in:0...1,step:0.05).accessibilityLabel("Particle density")
                LabeledContent("Roaming speed",value:travel.formatted(.percent))
                Slider(value:$travel,in:0.5...2,step:0.1).accessibilityLabel("Roaming speed").disabled(!roam)
                Toggle("React to voice amplitude",isOn:$audio)
                LabeledContent("Voice responsiveness",value:gain.formatted(.percent))
                Slider(value:$gain,in:0...2,step:0.05).accessibilityLabel("Voice responsiveness").disabled(!audio)
                Button("Restore gravity defaults") {
                    size = 48; strength = 0.8; density = 0.7; travel = 1; radius = 110; audio = true; intensity = 0.82; gain = 1; distort = true
                }
                Text("Lensing applies to supported content. Reduce Motion, VoiceOver and the keyboard suspend gravity. Low Power Mode limits the frame rate and particle count.")
            }
            Section("Interruptions") {
                Toggle("Allow local page context",isOn:$page)
                Toggle("Mute bubbles",isOn:$muted)
                Toggle("Speak suggestions aloud",isOn:$speech)
                Toggle("Sleep",isOn:$sleeping)
                Toggle("Focus",isOn:$focus)
                Text("Sleep, Focus and active focus sessions pause suggestions and roaming. Direct requests remain available. Spoken suggestions can be heard by others.").font(.footnote)
            }
            FridayPersonalityPanel()
            NavigationLink("Action permissions and history") { FridayAutonomyDesk() }
        }
        .safeAreaInset(edge:.top,spacing:0) {
            if visible { GravityPreview(owner:owner).allowsHitTesting(false).accessibilityHidden(true) }
        }
        .navigationTitle("Living Singularity")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            strength = min(1,max(0,strength))
            owner.preview = true
        }
        .onDisappear { owner.preview = false }
    }
}
