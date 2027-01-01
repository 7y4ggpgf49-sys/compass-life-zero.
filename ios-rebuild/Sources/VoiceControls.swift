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

private struct FridayVoiceEnginePicker: View {
    @EnvironmentObject private var voice:CompassVoice
    @EnvironmentObject private var backend:CompassBackend
    @AppStorage(FridaySpeechPolicy.originKey) private var consent = ""
    @AppStorage(FridaySpeechPolicy.voiceKey) private var choice = "bf_emma"
    @AppStorage("compass.assistant.forceLocal") private var forceLocal = false
    @AppStorage("friday.device.ai") private var deviceAI = false
    @State private var requestOrigin = ""
    @State private var review = false
    private var enabled:Bool { !consent.isEmpty && consent == backend.baseURL }
    var body:some View {
        Section {
            Toggle("Adaptive Kokoro speech",isOn:Binding(get:{ enabled },set:{ allowed in
                if allowed {
                    requestOrigin = backend.baseURL
                    review = true
                } else {
                    consent = ""
                    voice.resetSpeechPreference()
                }
            }))
            .disabled(!enabled && (backend.baseURL.isEmpty || forceLocal || deviceAI))
            .onChange(of:forceLocal || deviceAI) { _,local in
                if local {
                    review = false
                    if voice.preparingSpeech { voice.stop() }
                }
            }
            .confirmationDialog("Use the private server at "+requestOrigin+" for short server replies and the voice preview?",
                                isPresented:$review,titleVisibility:.visible) {
                Button("Allow this server") {
                    guard !forceLocal, !deviceAI, requestOrigin == backend.baseURL, backend.isConfigured else { return }
                    voice.resetSpeechPreference()
                    consent = requestOrigin
                }
                Button("Cancel",role:.cancel) {}
            }
            if enabled {
                Picker("British English voice",selection:$choice) {
                    Text("Emma").tag("bf_emma")
                    Text("Isabella").tag("bf_isabella")
                }.onChange(of:choice) { _,_ in voice.resetSpeechPreference() }
            }
            if voice.preparingSpeech {
                Button("Cancel audio preparation") { voice.stop() }
            } else if !voice.lastEngine.isEmpty {
                LabeledContent("Last playback",value:voice.lastEngine)
            }
        } header: { Text("Speech engine") } footer: {
            Text("Optional. Requires Kokoro on your connected private server. Sends short server-generated replies back to the same server for speech. Use Preview Friday to test it. Local answers, memory excerpts, agent voices, longer responses and fallback use Apple. Pitch and Irish voice preferences apply to Apple only.")
        }
    }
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
        FridayVoiceEnginePicker()
        Section {
            if let irish = CompassVoice.irishVoice {
                Button("Use \(irish.name) • Irish English") {
                    voice.resetSpeechPreference()
                    UserDefaults.standard.removeObject(forKey:FridaySpeechPolicy.originKey)
                    voiceID = irish.identifier
                }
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
