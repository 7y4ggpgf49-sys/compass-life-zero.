import SwiftUI
import AVKit

private struct AudioDestination: UIViewRepresentable {
    func makeUIView(context: Context) -> AVRoutePickerView {
        let picker = AVRoutePickerView()
        picker.tintColor = .systemYellow
        return picker
    }
    func updateUIView(_ view: AVRoutePickerView, context: Context) {}
}

struct VoiceControls: View {
    @EnvironmentObject private var voice: CompassVoice
    @AppStorage("friday.expression") private var expression = 0.5
    @AppStorage("compass.friday.voice") private var voiceID = ""
    @AppStorage("compass.audio.recover") private var recover = false
    @AppStorage("compass.audio.input") private var input = ""
    @AppStorage("compass.audio.language") private var language = ""
    @AppStorage("compass.audio.private") private var personalOnly = false

    var body: some View {
        Section {
            if let irish = CompassVoice.irishVoice {
                Button("Use \(irish.name) • Irish English") { voiceID = irish.identifier }
            } else {
                Text("For an Irish female voice, install an available Ireland voice in iPhone Accessibility speech settings. Friday uses an installed fallback until available.").font(.caption)
            }
            Text("Expression • \(Int(expression * 100))%")
            Slider(value:$expression,in:0...1,step:0.05).accessibilityLabel("Sentence pitch, speed and pauses")
            Text("In Shortcuts, add Ask Friday on this iPhone for general Apple Intelligence questions without opening Compass. Pass a previous answer to ask follow-ups. No always-on microphone or Compass data.").font(.caption)
            Picker("Dictation language", selection: $language) {
                Text("Device default").tag("")
                ForEach(voice.languages, id: \.self) { code in
                    Text(Locale.current.localizedString(forIdentifier: code) ?? code).tag(code)
                }
            }
            Picker("Microphone", selection: $input) {
                Text("Automatic").tag("")
                Text("Built-in").tag("phone")
                Text("Bluetooth headset").tag("headset")
            }
            Toggle("Require wired headphones or Bluetooth", isOn: $personalOnly)
            HStack {
                Text("Playback destination")
                Spacer()
                AudioDestination().frame(width: 44, height: 44)
            }
            Toggle("Resume interrupted listening once", isOn: $recover)
            DisclosureGroup("Audio diagnostics") {
                Text(voice.diagnostics).font(.caption).textSelection(.enabled)
                Button("Refresh audio details") { voice.inspectAudio() }
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    Link("Open app permissions", destination: url)
                }
            }
        } header: { Text("Audio and privacy") }
        footer: {
            Text("Bluetooth can include speakers. Check the output before sharing private details. Resume waits up to 25 seconds for iOS permission in an active conversation. It discards interrupted words. Device changes, pending approvals and backgrounding require a manual restart.")
        }
        .onAppear { voice.inspectAudio() }
        .onChange(of: language) { _, _ in voice.inspectAudio() }
    }
}
