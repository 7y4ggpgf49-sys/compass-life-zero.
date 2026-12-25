import SwiftUI
import Speech
import AVFoundation

@MainActor
final class CompassSpeechController: ObservableObject {
    @Published var transcript = ""
    @Published var status = "Speech permissions have not been requested."
    @Published var isListening = false
    private let engine = AVAudioEngine()
    private let synthesizer = AVSpeechSynthesizer()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private let recognizer = SFSpeechRecognizer(locale: Locale.current)

    func start() async {
        guard !isListening else { return }
        guard let recognizer, recognizer.isAvailable else {
            status = "Speech recognition is unavailable for the current language."
            return
        }
        let speechStatus: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard speechStatus == .authorized else {
            status = "Speech recognition permission was declined."
            return
        }
        let mic: Bool = await withCheckedContinuation { continuation in
            AVAudioSession.sharedInstance().requestRecordPermission { continuation.resume(returning: $0) }
        }
        guard mic else {
            status = "Microphone permission was declined."
            return
        }
        do {
            try startEngine(using: recognizer)
            status = recognizer.supportsOnDeviceRecognition
                ? "Listening. On-device recognition requested."
                : "Listening. This language requires Apple's speech service."
        } catch {
            stop()
            status = "Could not start the microphone session."
        }
    }

    private func startEngine(using recognizer: SFSpeechRecognizer) throws {
        stop()
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.record, mode: .measurement, options: [.duckOthers])
        try audioSession.setActive(true, options: .notifyOthersOnDeactivation)
        let recognition = SFSpeechAudioBufferRecognitionRequest()
        recognition.shouldReportPartialResults = true
        recognition.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition
        request = recognition
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: input.outputFormat(forBus: 0)) { buffer, _ in
            recognition.append(buffer)
        }
        engine.prepare()
        try engine.start()
        isListening = true
        task = recognizer.recognitionTask(with: recognition) { [weak self] result, error in
            Task { @MainActor in
                if let result { self?.transcript = result.bestTranscription.formattedString }
                if error != nil || result?.isFinal == true {
                    self?.stop()
                    self?.status = "Speech session ended."
                }
            }
        }
    }

    func stop() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        isListening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func speak() {
        guard !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let utterance = AVSpeechUtterance(string: transcript)
        utterance.voice = AVSpeechSynthesisVoice(language: Locale.current.identifier)
        synthesizer.speak(utterance)
        status = "Reading the current transcript aloud."
    }

    func clear() {
        stop()
        synthesizer.stopSpeaking(at: .immediate)
        transcript = ""
        status = "Transcript cleared."
    }
}

struct CompassVoiceView: View {
    @StateObject private var speech = CompassSpeechController()
    var body: some View {
        List {
            Section("Foreground voice") {
                Text(speech.status).font(.footnote).foregroundStyle(.secondary)
                Button {
                    Task { await speech.start() }
                } label: {
                    Label(speech.isListening ? "Listening…" : "Start voice capture", systemImage: "mic")
                }
                .disabled(speech.isListening)
                Button {
                    speech.stop()
                } label: {
                    Label("Stop listening", systemImage: "stop.circle")
                }
                .disabled(!speech.isListening)
                Button {
                    speech.speak()
                } label: {
                    Label("Read transcript aloud", systemImage: "speaker.wave.2")
                }
                .disabled(speech.transcript.isEmpty)
            }
            Section("Transcript") {
                Text(speech.transcript.isEmpty ? "Your recognized words appear here." : speech.transcript)
                    .textSelection(.enabled)
                Button("Clear transcript", role: .destructive) { speech.clear() }
                    .disabled(speech.transcript.isEmpty)
            }
            Section("Privacy and limits") {
                Text("Microphone and speech permissions are requested only when you start. On-device recognition is requested when the selected language supports it. Otherwise Apple's speech service may process audio. This is a foreground voice tool, not an always-listening assistant.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Voice")
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.interruptionNotification)) { note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw),
                  type == .began else { return }
            speech.stop()
            speech.status = "Audio was interrupted by iOS or another app. Start a new session when ready."
        }
        .onReceive(NotificationCenter.default.publisher(for: AVAudioSession.routeChangeNotification)) { note in
            guard let raw = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
                  let reason = AVAudioSession.RouteChangeReason(rawValue: raw),
                  reason == .oldDeviceUnavailable, speech.isListening else { return }
            speech.stop()
            speech.status = "The audio route changed. Listening stopped safely."
        }
        .onDisappear { speech.stop() }
    }
}
