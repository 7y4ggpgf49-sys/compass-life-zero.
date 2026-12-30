import SwiftUI
import UIKit

private struct FridayHeaderControl:UIViewRepresentable {
    let symbol,label,identifier:String
    let perform:() -> Void
    func makeUIView(context:Context) -> UIButton {
        var config = UIButton.Configuration.tinted()
        config.image = UIImage(systemName:symbol)
        config.baseForegroundColor = UIColor(Atlas.accent)
        config.cornerStyle = .capsule
        config.contentInsets = .zero
        let button = UIButton(configuration:config,primaryAction:UIAction { _ in perform() })
        button.accessibilityLabel = label
        button.accessibilityIdentifier = identifier
        return button
    }
    func updateUIView(_ button:UIButton,context:Context) {}
}

struct FridayVisibilitySwitch:UIViewRepresentable {
    @Binding var enabled:Bool
    func makeUIView(context:Context) -> UISwitch {
        let control = UISwitch()
        control.accessibilityLabel = "Show Living Singularity"
        control.accessibilityIdentifier = "friday.enabled"
        control.onTintColor = UIColor(Atlas.accent)
        control.addAction(UIAction { action in
            if let sender = action.sender as? UISwitch { enabled = sender.isOn }
        },for:.valueChanged)
        return control
    }
    func updateUIView(_ control:UISwitch,context:Context) {
        if control.isOn != enabled { control.setOn(enabled,animated:false) }
    }
}

struct FridayHome:View {
    @ObservedObject private var studio = StudioStore.shared
    @AppStorage("recovery.pause.effects") private var paused = false
    let conversation:AnyView
    @State private var setup = false
    @EnvironmentObject private var owner:LivingFriday
    var body:some View {
        VStack(spacing:0) {
            HStack {
                FridayHeaderControl(symbol:"arrow.down.right.and.arrow.up.left",label:"Minimize Friday",identifier:"friday.minimize") {
                    owner.minimize()
                }.frame(width:48,height:48)
                Spacer()
                Button { setup = true } label: { Image(systemName:"person.crop.circle.badge.plus").frame(width:44,height:44) }
                    .accessibilityLabel("Friday Life Setup")
                    .orbitSheet(isPresented:$setup) { NavigationStack { LifeSetup().toolbar { Button("Close") { setup = false } } } }
                Spacer()
                FridayHeaderControl(symbol:"waveform",label:"Start or stop listening",identifier:"friday.voice") {
                    owner.listen()
                }.frame(width:76,height:44)
                Spacer()
                FridayHeaderControl(symbol:"slider.horizontal.3",label:"Quick commands",identifier:"friday.commands") {
                    owner.menu = true
                }.frame(width:48,height:48)
            }
            .padding(.horizontal).foregroundStyle(Atlas.accent)
            if !paused { StudioAssistant(layout:studio.current) }
            conversation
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
            CompassList {
                if !muted && !owner.lastBubble.isEmpty {
                    Text(verbatim:owner.lastBubble).lineLimit(3).font(.callout)
                        .padding().compassCard().privacySensitive()
                }
                Section(owner.context ?? "Quick commands") {
                    if !owner.lastBubble.isEmpty {
                        Button("Reopen last dialogue") {
                            muted = false
                            owner.reopenBubble()
                        }.disabled(owner.expanded)
                    }
                    ForEach(FridayRegistry.suggestions(for:owner.context,pins:UserDefaults.standard.string(forKey:"workspace.pins") ?? ""),id:\.self) { command in
                        Button(command) { submit(command) }
                    }
                    Text("Try “Preview layout use Aurora” or “Preview layout switch to Orbit”.").font(.caption)
                    NavigationLink("Appearance Studio") { AppearanceStudio() }
                    NavigationLink("Life review") { LifePulseDesk() }
                    NavigationLink("Friday Life Setup") { LifeSetup() }
                    Button("List Friday commands") { submit("List Friday commands") }
                    Button("Open code editor") { submit("Open code editor") }
                }
                Section {
                    Button("Start a conversation here") {
                        owner.menu = false
                        Task { @MainActor in
                            try? await Task.sleep(for:.milliseconds(450))
                            if owner.phase == .active && !owner.menu { owner.listen() }
                        }
                    }
                    Toggle("Sleep",isOn:$sleeping)
                    Toggle("Focus",isOn:$focus)
                    Toggle("Mute Friday",isOn:$muted)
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
            }.pageIdentity("FridayQuickPanel").navigationTitle("Friday").navigationBarTitleDisplayMode(.inline)
                .toolbar { Button("Close") { owner.menu = false } }
        }
    }
    private func submit(_ command:String) {
        owner.menu = false
        Task { @MainActor in
            try? await Task.sleep(for:.milliseconds(460))
            if owner.phase == .active && !Task.isCancelled {
                guard owner.orbitDraft.isEmpty, owner.reviewMessage == nil else { owner.compose(); return }
                owner.submitOrbit(command)
            }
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
    @AppStorage("gravity.readingSeconds") private var readingSeconds = 14
    @AppStorage("singularity.speech") private var speech = true
    @AppStorage("friday.startup") private var startup = true
    @AppStorage("friday.greeting") private var greeting = true
    @AppStorage("friday.interrupt") private var interrupt = false
    @AppStorage("friday.automic") private var autoMic = false
    @AppStorage("compass.friday.repeat") private var continuous = false
    @AppStorage("friday.follow.pages") private var follow = false
    @AppStorage("compass.audio.recover") private var recover = false
    @AppStorage("compass.friday.review") private var review = false
    @AppStorage("singularity.x") private var x = 0.97
    @AppStorage("singularity.y") private var y = 0.10
    var body:some View {
        CompassForm("FridayPreferences",["Living Singularity", "Dialogue absorption", "Gravity and motion", "Awakening and conversation", "Interruptions"]) {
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
                Text("Tap to type in place, double tap for voice, hold for commands or drag to move. Turn exploration off to stay near your chosen position.").font(.footnote)
            }.id("Living Singularity")
            Section("Dialogue absorption") {
                Picker("Keep final passage visible",selection:$readingSeconds) {
                    Text("At least 14 seconds").tag(14)
                    Text("At least 30 seconds").tag(30)
                    Text("At least a minute").tag(60)
                    Text("At least two minutes").tag(120)
                    Text("Until dismissed or replaced").tag(0)
                }
                Text("Pin pauses the passage. Dismiss still absorbs it immediately.").font(.caption)
                LabeledContent("Animation duration", value: String(format:"%.2f s",FridayBubblePolicy.duration(speed:bubbleSpeed)))
                Slider(value:$bubbleSpeed,in:0.5...2,step:0.1).accessibilityLabel("Dialogue animation speed")
                Text("Long replies spiral inward a few lines at a time. Tap the words for the full conversation. Pin to keep reading or hold Friday to reopen the last message.")
                    .font(.footnote)
            }.id("Dialogue absorption")
            Section("Gravity and motion") {
                Text("Adjust gravity, particle density and disk brightness together.").font(.caption)
                ScrollView(.horizontal,showsIndicators:false) {
                    HStack {
                        Button("Subtle") { strength = 0.3; density = 0.25; intensity = 0.55 }
                        Button("Original") { strength = 0.8; density = 0.7; intensity = 0.82 }
                        Button("Vivid") { strength = 1; density = 1; intensity = 1 }
                    }.buttonStyle(.bordered)
                }
                LabeledContent("Accretion disk intensity",value:intensity.formatted(.percent))
                Slider(value:$intensity,in:0...1,step:0.05).accessibilityLabel("Accretion disk intensity")
                if FridayGravity.supported {
                    Toggle("Distort interface",isOn:$distort)
                    LabeledContent("Distortion radius",value:"\(Int(radius)) pt")
                    Slider(value:$radius,in:60...180,step:5).accessibilityLabel("Distortion radius")
                    LabeledContent("Gravity strength",value:strength.formatted(.percent))
                    Slider(value:$strength,in:0...1,step:0.05).accessibilityLabel("Gravity strength")
                } else { Text("Metal lensing is unavailable on this device. Friday uses Canvas.") }
                DisclosureGroup("Tune Friday by activity") {
                    ForEach(SingularityMood.allCases,id:\.rawValue) { mood in
                        ActivityGain(mood)
                    }
                }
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
            }.id("Gravity and motion")
            Section("Awakening and conversation") {
                FridayConversationSetup()
                Toggle("Wake on launch",isOn:$startup).onChange(of:startup) { _,value in
                    if value { owner.awake = true }
                }
                if !owner.awake { Button("Wake Friday now") { owner.awake = true; visible = true } }
                Toggle("Greet me after unlocking",isOn:$greeting).disabled(!startup)
                Toggle("Start listening automatically",isOn:$autoMic)
                Toggle("Listen again after replies",isOn:$continuous).disabled(review)
                Toggle("Continue across pages",isOn:$follow).disabled(!continuous || review)
                Toggle("Interrupt Friday by voice",isOn:$interrupt)
                Text("During a voice conversation, say “Friday, wait” or “Friday, stop”. Wait for listening to resume before continuing. Uses the microphone and on-device recognition during playback on supported routes.").font(.footnote)
                Toggle("Recover interrupted audio",isOn:$recover)
                Text("Tap Reply to type, or tap the microphone beside the dialogue to speak. Double-tap Friday to start or stop a voice turn. Enable microphone and speech access with a manual voice request first. Listening pauses during playback and when Compass leaves the foreground.").font(.footnote)
            }.id("Awakening and conversation")
            Section("Interruptions") {
                Toggle("Allow local page context",isOn:$page)
                Toggle("Mute Friday",isOn:$muted)
                Toggle("Speak suggestions aloud",isOn:$speech)
                Toggle("Sleep",isOn:$sleeping)
                Toggle("Focus",isOn:$focus)
                Text("Sleep, Focus and active focus sessions pause suggestions and roaming. Direct requests remain available. Spoken suggestions can be heard by others.").font(.footnote)
            }.id("Interruptions")
            FridayPersonalityPanel()
            NavigationLink("Action permissions and history") { FridayAutonomyDesk() }
        }
        .safeAreaInset(edge:.top,spacing:0) {
            if visible { GravityPreview(owner:owner).allowsHitTesting(false).accessibilityHidden(true) }
        }
        .pageIdentity("FridayPreferences").navigationTitle("Living Singularity")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            strength = min(1,max(0,strength))
            owner.preview = true
        }
        .onDisappear { owner.preview = false }
    }
}

private struct ActivityGain:View {
    private let label:String
    @AppStorage private var value:Double
    init(_ mood:SingularityMood) {
        label = mood.rawValue.capitalized
        _value = AppStorage(wrappedValue:1.0,"gravity.state."+mood.rawValue)
    }
    var body:some View {
        VStack {
            LabeledContent(label,value:value.formatted(.percent))
            Slider(value:$value,in:0.5...1.5,step:0.05).accessibilityLabel(label)
        }
    }
}
