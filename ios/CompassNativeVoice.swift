import SwiftUI
import Speech
import AVFoundation
import AppIntents

// Local recognition only. No cloud transcription fallback or private web-vault access.
@MainActor
final class CompassNativeVoice: ObservableObject {
    @Published private(set) var listening = false
    @Published private(set) var requesting = false
    @Published private(set) var transcript = ""
    @Published private(set) var status = "Tap Listen to dictate a local check-in command."
    private let engine = AVAudioEngine()
    private let synthesizer = AVSpeechSynthesizer()
    private var recognition: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var tapInstalled = false
    private var generation = 0
    private var timeout: Task<Void, Never>?
    private var audioSessionActive = false

    var proposedMinutes: Int? {
        Self.parseMinutes(transcript)
    }

    static func parseMinutes(_ text: String) -> Int? {
        let clean = text.lowercased().replacingOccurrences(of: "-", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "[.!?]+$", with: "", options: .regularExpression)
        let words = clean.split(separator: " ").map(String.init)
        let prefixes = [["schedule", "check", "in", "in"], ["remind", "me", "in"]]
        guard let prefix = prefixes.first(where: { words.starts(with: $0) }),
              words.count == prefix.count + 2, let unit = words.last,
              ["minute", "minutes"].contains(unit) else { return nil }
        let token = words[prefix.count]
        let numbers = ["one":1,"two":2,"three":3,"four":4,"five":5,"six":6,"seven":7,"eight":8,"nine":9,"ten":10,"fifteen":15,"twenty":20,"thirty":30,"forty":40,"sixty":60]
        guard let value = Int(token) ?? numbers[token], (1...1440).contains(value) else { return nil }
        return value
    }

    private func cleanupAudio() {
        timeout?.cancel()
        timeout = nil
        if engine.isRunning { engine.stop() }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        request?.endAudio()
        recognition?.cancel()
        request = nil
        recognition = nil
        if audioSessionActive {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            audioSessionActive = false
        }
        listening = false
    }

    func stop(clear: Bool = false) {
        generation += 1
        requesting = false
        cleanupAudio()
        synthesizer.stopSpeaking(at: .immediate)
        if clear { transcript = "" }
        status = clear ? "Voice paused." : "Review the transcript before scheduling."
    }

    func listen() async {
        guard !listening && !requesting else { return }
        generation += 1
        let ticket = generation
        requesting = true
        transcript = ""
        status = "Requesting on-device speech permission."
        defer { if ticket == generation { requesting = false } }
        let speech = await withCheckedContinuation { (continuation: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard ticket == generation else { return }
        guard speech == .authorized,
              let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en_US")),
              recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            status = "On-device recognition is unavailable or not authorized. Cloud speech is not used."
            return
        }
        let microphone = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
        }
        guard ticket == generation else { return }
        guard microphone else { status = "Microphone permission denied."; return }
        do {
            synthesizer.stopSpeaking(at: .immediate)
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement)
            try session.setActive(true)
            audioSessionActive = true
            let bufferRequest = SFSpeechAudioBufferRecognitionRequest()
            bufferRequest.requiresOnDeviceRecognition = true
            bufferRequest.shouldReportPartialResults = true
            request = bufferRequest
            let input = engine.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                cleanupAudio()
                status = "No usable microphone input."
                return
            }
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                bufferRequest.append(buffer)
            }
            tapInstalled = true
            engine.prepare()
            try engine.start()
            listening = true
            status = "Listening locally for up to 15 seconds."
            recognition = recognizer.recognitionTask(with: bufferRequest) { [weak self] result, error in
                let text = result?.bestTranscription.formattedString
                let finished = result?.isFinal == true
                let failed = error != nil
                Task { @MainActor [weak self] in
                    guard let self, ticket == self.generation else { return }
                    if let text { self.transcript = String(text.prefix(200)) }
                    if finished || failed {
                        self.stop()
                        if failed && self.transcript.isEmpty { self.status = "Speech recognition interrupted. Tap Listen to retry." }
                    }
                }
            }
            timeout = Task { [weak self] in
                try? await Task.sleep(for: .seconds(15))
                guard !Task.isCancelled, let self, ticket == self.generation else { return }
                self.stop()
            }
        } catch {
            cleanupAudio()
            status = "Microphone could not start. Tap Listen to retry."
        }
    }

    func speakReview() {
        guard !listening && !requesting else { return }
        let text = proposedMinutes.map { "Check-in proposal in \($0) minutes. Review and approve to schedule." }
            ?? "No supported command recognized. Try remind me in fifteen minutes."
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = AVSpeechSynthesisVoice(language: "en-US")
        synthesizer.speak(utterance)
    }
}

struct OpenCompassIntent: AppIntent {
    static var title: LocalizedStringResource = "Open Compass"
    static var description = IntentDescription("Open the Compass companion. Authentication remains required.")
    static var openAppWhenRun = true
    func perform() async throws -> some IntentResult { .result() }
}

struct CompassShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: OpenCompassIntent(),
                    phrases: ["Open \(.applicationName)"],
                    shortTitle: "Open Compass", systemImageName: "location.north.circle")
    }
}
