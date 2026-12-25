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
    private var interruptionObserver: NSObjectProtocol?
    private var routeObserver: NSObjectProtocol?
    private var shouldResumeAfterInterruption = false
    private var isRecoveringAudio = false

    init() {
        interruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification, object: AVAudioSession.sharedInstance(), queue: .main
        ) { [weak self] notification in
            Task { @MainActor in self?.handleInterruption(notification) }
        }
        routeObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.routeChangeNotification, object: AVAudioSession.sharedInstance(), queue: .main
        ) { [weak self] notification in
            Task { @MainActor in self?.handleRouteChange(notification) }
        }
    }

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
        tearDownAudioSession()
        let audioSession = AVAudioSession.sharedInstance()
        try audioSession.setCategory(.playAndRecord, mode: .measurement, options: [.allowBluetooth, .allowBluetoothA2DP, .duckOthers])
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
                    guard self?.isRecoveringAudio != true else { return }
                    self?.stop()
                    self?.status = "Speech session ended."
                }
            }
        }
    }

    func stop() {
        shouldResumeAfterInterruption = false
        isRecoveringAudio = false
        tearDownAudioSession()
        status = "Listening stopped."
    }

    private func tearDownAudioSession() {
        if engine.isRunning { engine.stop() }
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        isListening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    private func handleInterruption(_ notification: Notification) {
        guard let raw = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
              let type = AVAudioSession.InterruptionType(rawValue: raw) else { return }
        switch type {
        case .began:
            shouldResumeAfterInterruption = isListening
            if shouldResumeAfterInterruption {
                isRecoveringAudio = true
                tearDownAudioSession()
                status = "Audio interrupted. Waiting to resume."
            }
        case .ended:
            let rawOptions = notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
            let options = AVAudioSession.InterruptionOptions(rawValue: rawOptions)
            guard shouldResumeAfterInterruption, options.contains(.shouldResume) else {
                shouldResumeAfterInterruption = false
                status = "Audio interruption ended. Tap Start to listen again."
                return
            }
            shouldResumeAfterInterruption = false
            recoverAudioSession(message: "Listening resumed after interruption.")
        @unknown default:
            shouldResumeAfterInterruption = false
        }
    }

    private func handleRouteChange(_ notification: Notification) {
        guard isListening,
              let raw = notification.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              let reason = AVAudioSession.RouteChangeReason(rawValue: raw) else { return }
        switch reason {
        case .newDeviceAvailable, .oldDeviceUnavailable, .override:
            isRecoveringAudio = true
            tearDownAudioSession()
            recoverAudioSession(message: "Audio route changed. Listening resumed on the active route.")
        default:
            break
        }
    }

    private func activeRouteDescription() -> String {
        let route = AVAudioSession.sharedInstance().currentRoute
        let inputs = route.inputs.map(\.portName)
        let outputs = route.outputs.map(\.portName)
        let inputText = inputs.isEmpty ? "default input" : inputs.joined(separator: ", ")
        let outputText = outputs.isEmpty ? "default output" : outputs.joined(separator: ", ")
        return "Audio input: \(inputText). Output: \(outputText)."
    }

    private func recoverAudioSession(message: String) {
        guard let recognizer, recognizer.isAvailable else {
            status = "Audio route changed, but speech recognition is unavailable. Tap Start to retry."
            return
        }
        do {
            try startEngine(using: recognizer)
            isRecoveringAudio = false
            status = message + " " + activeRouteDescription()
        } catch {
            tearDownAudioSession()
            status = "Could not restore the audio session. Tap Start to retry."
        }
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

