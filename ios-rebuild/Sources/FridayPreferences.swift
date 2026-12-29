import SwiftUI

struct FridayHome:View {
    @EnvironmentObject private var owner:LivingFriday
    var body:some View {
        NavigationStack {
            List {
                Section("Friday") {
                    Button("Resume conversation") { owner.open() }
                    Button("Start or stop listening") { owner.listen() }
                    Button("Quick commands") { owner.menu = true }
                    NavigationLink("Living Singularity settings") { FridayPreferences() }
                    NavigationLink("Action permissions") { FridayAutonomyDesk() }
                    NavigationLink("Start Friday outside Compass") { FridayLaunchSettings() }
                    NavigationLink("Friday commands and source code") { FridayCodeDesk() }
                }
                NavigationLink("Command center") { CommandCenterDesk() }
                NavigationLink("Saved conversations") { ConversationArchive() }
            }.navigationTitle("Friday")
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
                    Button("Hide for 15 minutes") {
                        voice.stop()
                        owner.hiddenUntil = Date().addingTimeInterval(900)
                        owner.minimize()
                    }
                    NavigationLink("Appearance and personality") { FridayPreferences() }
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
    @AppStorage("singularity.diameter") private var size = 56.0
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
                LabeledContent("Diameter",value:"\(Int(size)) pt")
                Slider(value:$size,in:40...80,step:1).accessibilityLabel("Friday diameter").accessibilityValue("\(Int(size)) points")
                Toggle("Explore open space",isOn:$roam)
                Button("Return to the upper right") {
                    visible = true; owner.hiddenUntil = nil; x = 0.97; y = 0.10; owner.reset = UUID()
                }
                Text("Tap for full conversation, double tap for voice, hold for commands or drag to move. Turn exploration off to stay near your chosen position.").font(.footnote)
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
        }.navigationTitle("Living Singularity")
    }
}
