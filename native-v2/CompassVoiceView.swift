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

  private func prepareCommand() {
        let clean = speech.transcript.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = clean.lowercased()
        let prefixes = [("save task ", "Task"), ("save note ", "Note")]
        guard let match = prefixes.first(where: { lower.hasPrefix($0.0) }) else {
            pendingCommandType = ""
            pendingCommandText = ""
            speech.status = "Command not recognized. Say save task or save note, followed by the text."
            return
        }
        let value = String(clean.dropFirst(match.0.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty, value.count <= 500 else {
            speech.status = "Voice command text must contain 1 to 500 characters."
            return
        }
        pendingCommandType = match.1
        pendingCommandText = value
        speech.status = "Command interpreted. Review the text and approve before saving."
    }

    private func saveCommand() {
        guard !pendingCommandText.isEmpty, pendingCommandText.count <= 500 else { return }
        let module = pendingCommandType == "Task" ? "planning" : "chat"
        let category = pendingCommandType == "Task" ? "Task" : "Voice note"
        context.insert(CompassEntry(moduleID: module, title: pendingCommandText,
                                    details: "Created from an approved foreground voice command.",
                                    category: category))
        CompassNativeHaptics.success()
        speech.status = "\(pendingCommandType) saved locally."
        pendingCommandType = ""
        pendingCommandText = ""
    }
}

