import AVFoundation
import NaturalLanguage
import Combine
import Speech
import UIKit

@MainActor
final class CompassVoice: NSObject, ObservableObject {
    static var inputGranted:Bool {
        AVAudioApplication.shared.recordPermission == .granted &&
        SFSpeechRecognizer.authorizationStatus() == .authorized
    }
    @Published private(set) var listening = false
    @Published private(set) var speaking = false
    @Published private(set) var preparingSpeech = false
    @Published private(set) var lastEngine = ""
    private var neuralRender:Task<FridayWaveform,Error>?
    private var backoffUntil:TimeInterval = 0
    @Published private(set) var partial = ""
    private(set) var brightness = 0.0
    @Published private(set) var levels = Array(repeating: Float.zero, count: 24)
    struct VoiceChoice: Identifiable {
        let id: String
        let name: String
    }

    static var englishVoices: [VoiceChoice] {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language.hasPrefix("en-") && !$0.voiceTraits.contains(.isPersonalVoice) }
            .sorted { $0.language == $1.language ? $0.name < $1.name : $0.language < $1.language }
            .map { VoiceChoice(id: $0.identifier, name: $0.name + " • " + $0.language) }
    }

    static var irishVoice: AVSpeechSynthesisVoice? {
        AVSpeechSynthesisVoice.speechVoices()
            .filter { $0.language == "en-IE" && $0.gender == .female && !$0.voiceTraits.contains(.isPersonalVoice) }
            .max { $0.quality.rawValue < $1.quality.rawValue }
    }

    private func fridayVoice() -> AVSpeechSynthesisVoice? {
        let selected = UserDefaults.standard.string(forKey: "compass.friday.voice") ?? ""
        if !selected.isEmpty, let installed = AVSpeechSynthesisVoice(identifier: selected) { return installed }
        return Self.irishVoice
            ?? AVSpeechSynthesisVoice(language: "en-IE") ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    private let audio = AVAudioSession.sharedInstance()
    private let synthesizer = AVSpeechSynthesizer()
    private var playback:AVAudioPlayer?
    private var rendering:AVSpeechSynthesizer?
    private var recognizer: SFSpeechRecognizer?
    private var recoveryID: UUID?
    private var resumeAllowed: Bool?
    @Published private(set) var recovering = false
    @Published private(set) var needsReview = false
    @Published private(set) var diagnostics = ""
    @Published private(set) var route = ""
    private(set) lazy var languages = SFSpeechRecognizer.supportedLocales().map(\.identifier).sorted()
    private var lastCapture = "No capture yet"

    private func makeRecognizer() -> SFSpeechRecognizer? {
        let code = UserDefaults.standard.string(forKey: "compass.audio.language") ?? ""
        return code.isEmpty ? SFSpeechRecognizer() : SFSpeechRecognizer(locale: Locale(identifier: code))
    }

    func inspectAudio() {
        let engine = makeRecognizer()
        let output = audio.currentRoute.outputs.map { $0.portType.rawValue }.joined(separator: ", ")
        let microphone = AVAudioApplication.shared.recordPermission == .granted ? "allowed" : "not granted"
        let speech = SFSpeechRecognizer.authorizationStatus() == .authorized ? "allowed" : "not granted"
        let offline = engine?.supportsOnDeviceRecognition == true ? "supported" : "unavailable"
        diagnostics = ["Microphone • " + microphone, "Recognition • " + speech,
                       "Language • " + (engine?.locale.identifier ?? "unavailable"), "Offline • " + offline,
                       "Output • " + output, "Voice • " + (fridayVoice()?.name ?? "default"), lastCapture].joined(separator: "\n")
    }
    private var engine: AVAudioEngine?
    private var task: SFSpeechRecognitionTask?
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var result: CheckedContinuation<String, Error>?
    private var timer: Task<Void, Never>?
    private var endpoint = VoiceEndpoint()
    private var start: TimeInterval = 0
    private var elapsed: TimeInterval { ProcessInfo.processInfo.systemUptime - start }
    private var generation = UUID()
    private var active = false
    private var interruption: String?

    override init() {
        super.init()
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(interrupted), name: AVAudioSession.interruptionNotification, object: audio)
        center.addObserver(self,selector:#selector(mediaReset),name:AVAudioSession.mediaServicesWereResetNotification,object:nil)
        center.addObserver(self, selector: #selector(routeChanged), name: AVAudioSession.routeChangeNotification, object: audio)
    }

    @objc nonisolated private func mediaReset(_ notification:Notification) {
        Task { @MainActor in
            let resume = self.listening
            self.stop("Audio services restarted. Tap the microphone to reconnect.")
            if resume { self.recoveryID = self.generation; self.resumeAllowed = true }
        }
    }

    @objc nonisolated private func interrupted(_ note: Notification) {
        guard let type = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return }
        let options = note.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0
        Task { @MainActor in
            if type == AVAudioSession.InterruptionType.began.rawValue {
                let interrupted = self.listening
                self.stop("Audio interrupted. Tap the microphone to resume.")
                if interrupted { self.recoveryID = self.generation }
            } else if type == AVAudioSession.InterruptionType.ended.rawValue, self.recoveryID != nil {
                self.resumeAllowed = AVAudioSession.InterruptionOptions(rawValue: options).contains(.shouldResume)
            }
        }
    }

    @objc nonisolated private func routeChanged(_ note: Notification) {
        guard let reason = note.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt,
              reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue ||
              reason == AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue else { return }
        Task { @MainActor in
            let resume = self.listening && reason == AVAudioSession.RouteChangeReason.newDeviceAvailable.rawValue
            self.stop("Audio device changed. Tap the microphone to use the new route.")
            if resume {
                let ticket = self.generation
                self.recoveryID = ticket
                try? await Task.sleep(for:.milliseconds(650))
                if self.generation == ticket { self.resumeAllowed = true }
            }
        }
    }

    private func failure(_ description: String) -> NSError {
        NSError(domain: "CompassVoice", code: 1, userInfo: [NSLocalizedDescriptionKey: description])
    }

    private var interruptionTap:FridayInterruption?
    private(set) var wasInterruptedByUser = false
    func stop(_ reason: String? = nil) {
        neuralRender?.cancel()
        neuralRender = nil
        if preparingSpeech { preparingSpeech = false }
        interruptionTap?.stop()
        interruptionTap = nil
        generation = UUID()
        recoveryID = nil
        resumeAllowed = nil
        recovering = false
        interruption = reason
        if speaking { synthesizer.stopSpeaking(at: .immediate) }
        playback?.stop()
        playback = nil
        rendering?.stopSpeaking(at:.immediate)
        rendering = nil
        brightness = 0
        speaking = false
        levels = Array(repeating:0,count:24)
        let error: Error = reason.map { failure($0) as Error } ?? CancellationError()
        finish(.failure(error))
    }

    private func endInput() {
        guard let engine else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        self.engine = nil
        request?.endAudio()
        listening = false
    }

    private func finish(_ outcome: Result<String, Error>) {
        timer?.cancel()
        timer = nil
        endInput()
        task?.cancel()
        task = nil
        request = nil
        if active {
            try? audio.setActive(false, options: .notifyOthersOnDeactivation)
            active = false
        }
        partial = ""
        result?.resume(with: outcome)
        result = nil
    }

    // AVSpeechSynthesizer's speaker path has no meter. Use the same configured
    // utterance with its PCM writer and measure the signal actually being played.
    nonisolated private static func sink(_ stream:FridayWaveform) -> (AVAudioBuffer) -> Void {
        { buffer in
            guard let pcm = buffer as? AVAudioPCMBuffer else { stream.reject(); return }
            let frames = Int(pcm.frameLength)
            guard frames > 0 else { stream.finish(); return }
            let rate = Int(pcm.format.sampleRate)
            guard pcm.format.channelCount == 1 else { stream.reject(); return }
            if let samples = pcm.int16ChannelData?[0] {
                stream.append(UnsafeBufferPointer(start:samples,count:frames),rate:rate)
            } else if let samples = pcm.floatChannelData?[0] {
                let values:[Int16] = (0..<frames).map { index in
                    let sample = samples[index]
                    return sample.isFinite ? Int16(max(-1,min(sample,1))*32767) : 0
                }
                values.withUnsafeBufferPointer { stream.append($0,rate:rate) }
            } else { stream.reject() }
        }
    }
    private func metered(_ utterance:AVSpeechUtterance,id:UUID) async throws -> Bool {
        let stream = FridayWaveform()
        let source = AVSpeechSynthesizer()
        rendering = source
        defer {
            if generation == id { rendering = nil; playback = nil }
            source.stopSpeaking(at:.immediate)
        }
        guard let copy = utterance.copy() as? AVSpeechUtterance else { return false }
        source.write(copy,toBufferCallback:Self.sink(stream))
        let end = Date().addingTimeInterval(4)
        while !stream.ready && Date() < end {
            try await Task.sleep(for:.milliseconds(25))
            guard generation == id else { throw CancellationError() }
        }
        return try await play(stream,id:id)
    }

    private func play(_ stream:FridayWaveform,id:UUID,engine:String = "Apple") async throws -> Bool {
        guard let bytes = stream.data(), let player = try? AVAudioPlayer(data:bytes) else { return false }
        try Task.checkCancellation()
        guard generation == id, UIApplication.shared.applicationState == .active else { throw CancellationError() }
        player.isMeteringEnabled = true
        playback = player
        if wasInterruptedByUser { return true }
        guard player.play() else { return false }
        if lastEngine != engine { lastEngine = engine }
        if !speaking { speaking = true }
        defer {
            if generation == id { brightness = 0; levels = Array(repeating:0,count:24) }
        }
        while player.isPlaying {
            player.updateMeters()
            brightness = stream.brightness(at:player.currentTime)
            levels = Array(levels.dropFirst()) + [FridayWaveform.strength(decibels:player.averagePower(forChannel:0))]
            try await Task.sleep(for:.milliseconds(40))
            guard generation == id else { throw CancellationError() }
        }
        return true
    }

    private func neural(_ text:String,id:UUID,backend:CompassBackend,rate:Float) async throws -> FridayWaveform? {
        let prefs = UserDefaults.standard
        let choice = prefs.string(forKey:FridaySpeechPolicy.voiceKey) ?? "bf_emma"
        let connection = backend.connectionID
        guard ProcessInfo.processInfo.systemUptime >= backoffUntil,
              let request = try? backend.privateSpeechRequest(text:text,speed:rate,voice:choice) else { return nil }
        let render = Task { try await FridaySpeechTransport.fetch(request) }
        neuralRender = render
        preparingSpeech = true
        defer {
            if generation == id { neuralRender = nil; preparingSpeech = false }
        }
        let output = await withTaskCancellationHandler {
            await render.result
        } onCancel: { render.cancel() }
        try Task.checkCancellation()
        guard generation == id, connection == backend.connectionID,
              prefs.string(forKey:FridaySpeechPolicy.originKey) == backend.baseURL,
              UIApplication.shared.applicationState == .active else { throw CancellationError() }
        if case .success(let stream) = output { return stream }
        backoffUntil = ProcessInfo.processInfo.systemUptime + 45
        return nil
    }

    func resetSpeechPreference() {
        stop()
        backoffUntil = 0
        lastEngine = ""
    }

    func speak(_ text: String,interruptible:Bool = false,voiceID:String = "",source:CompassBackend? = nil) async throws {
        try Task.checkCancellation()
        guard UIApplication.shared.applicationState == .active else { throw CancellationError() }
        stop()
        let id = generation
        let prefs = UserDefaults.standard
        let pitch = (prefs.object(forKey: "compass.friday.pitch") as? NSNumber)?.floatValue ?? 0.94
        let speed = (prefs.object(forKey: "compass.friday.speed") as? NSNumber)?.floatValue ?? 1
        let cleaned = text.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "`", with: "")
        let expression = min(1,max(0,(prefs.object(forKey:"friday.expression") as? NSNumber)?.floatValue ?? 0.5))
        var neuralWave:FridayWaveform?
        if let source, voiceID.isEmpty {
            let rate = FridaySpeechPolicy.rate(text:cleaned,speed:speed,expression:expression)
            neuralWave = try await neural(cleaned,id:id,backend:source,rate:rate)
        }
        try Task.checkCancellation()
        guard generation == id, UIApplication.shared.applicationState == .active else { throw CancellationError() }
        wasInterruptedByUser = false
        if interruptible,Self.inputGranted,UserDefaults.standard.bool(forKey:"friday.interrupt"),
           let recognizer = makeRecognizer(),recognizer.supportsOnDeviceRecognition,recognizer.isAvailable {
            let tap = FridayInterruption()
            do {
                try audio.setCategory(.playAndRecord,mode:.voiceChat,options:[.allowBluetooth,.defaultToSpeaker])
                try audio.setActive(true)
                try tap.start(recognizer:recognizer,output:text) { [weak self] in
                    guard let self,self.generation == id,self.speaking else { return }
                    self.wasInterruptedByUser = true
                    self.brightness = 0
                    self.levels = Array(repeating:0,count:24)
                    self.playback?.stop()
                    self.synthesizer.stopSpeaking(at:.immediate)
                }
                interruptionTap = tap
            } catch { tap.stop() }
        }
        if interruptionTap == nil {
            try audio.setCategory(.playback, mode: .spokenAudio)
            try audio.setActive(true)
        }
        active = true
        defer { if generation == id { stop() } }
        if prefs.bool(forKey: "compass.audio.private") {
            let allowed: [AVAudioSession.Port] = [.headphones, .bluetoothA2DP, .bluetoothHFP, .bluetoothLE]
            guard !audio.currentRoute.outputs.isEmpty, audio.currentRoute.outputs.allSatisfy({ allowed.contains($0.portType) })
            else { throw failure("Reply is on screen. Connect headphones or disable private playback.") }
        }
        if let neuralWave, try await play(neuralWave,id:id,engine:"Kokoro on private server") { return }
        let tokenizer = NLTokenizer(unit:.sentence)
        tokenizer.string = cleaned
        var sentences: [String] = []
        if expression > 0 {
            tokenizer.enumerateTokens(in:cleaned.startIndex..<cleaned.endIndex) { range,_ in
                sentences.append(String(cleaned[range]).trimmingCharacters(in:.whitespacesAndNewlines))
                return sentences.count < 80
            }
        }
        if sentences.isEmpty || sentences.count >= 80 { sentences = [cleaned] }
        let chosen = !voiceID.isEmpty && Self.englishVoices.contains(where:{$0.id == voiceID}) ? AVSpeechSynthesisVoice(identifier:voiceID) : fridayVoice()
        levels = Array(repeating:0,count:24)
        speaking = true
        var useMeter = !ProcessInfo.processInfo.isLowPowerModeEnabled && UserDefaults.standard.object(forKey:"friday.bar") as? Bool != false
        for (index,text) in sentences.enumerated() {
            if wasInterruptedByUser { break }
            let utterance = AVSpeechUtterance(string:text)
            let inflection: Float = text.hasSuffix("?") ? 0.1 : (index.isMultiple(of:2) ? 0.025 : -0.025)
            let cadence: Float = text.count > 90 ? -0.045 : 0.02
            utterance.rate = AVSpeechUtteranceDefaultSpeechRate * min(1.3, max(0.7, speed + expression * cadence))
            utterance.pitchMultiplier = min(1.2, max(0.8, pitch + expression * inflection))
            utterance.postUtteranceDelay = Double(expression) * 0.16
            utterance.voice = chosen
            try Task.checkCancellation()
            guard id == generation else { throw CancellationError() }
            if useMeter && text.count < 600 {
                if try await metered(utterance,id:id) { continue }
            }
            guard id == generation,!Task.isCancelled else { throw CancellationError() }
            if wasInterruptedByUser { break }
            useMeter = false
            levels = Array(repeating:0,count:24)
            if lastEngine != "Apple" { lastEngine = "Apple" }
            synthesizer.speak(utterance)
        }
        repeat {
            try await Task.sleep(for: .milliseconds(120))
            guard generation == id else {
                if let interruption { throw failure(interruption) }
                throw CancellationError()
            }
        } while synthesizer.isSpeaking
    }

    func listenOnce(localOnly: Bool, allowRecovery: Bool = false) async throws -> String {
        wasInterruptedByUser = false
        needsReview = false
        do { return try await captureOnce(localOnly: localOnly) }
        catch {
            guard allowRecovery, UserDefaults.standard.bool(forKey: "compass.audio.recover"),
                  let expected = recoveryID, generation == expected else { throw error }
            recovering = true
            defer { recovering = false; recoveryID = nil }
            for _ in 0..<100 {
                try Task.checkCancellation()
                guard generation == expected, UIApplication.shared.applicationState != .background else { throw CancellationError() }
                if resumeAllowed == false { break }
                if resumeAllowed == true && UIApplication.shared.applicationState == .active {
                    return try await captureOnce(localOnly: localOnly)
                }
                try await Task.sleep(for: .milliseconds(250))
            }
            throw error
        }
    }

    private func captureOnce(localOnly: Bool) async throws -> String {
        stop()
        let id = generation
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        try Task.checkCancellation()
        guard speech == .authorized else { throw failure("Allow speech recognition in iPhone Settings.") }
        let mic = await AVAudioApplication.requestRecordPermission()
        try Task.checkCancellation()
        // Permission sheets can complete a moment before the app becomes active.
        for _ in 0..<20 where UIApplication.shared.applicationState == .inactive {
            try await Task.sleep(for: .milliseconds(100))
        }
        guard generation == id, UIApplication.shared.applicationState == .active else { throw CancellationError() }
        guard mic else { throw failure("Allow microphone access in iPhone Settings.") }
        recognizer = makeRecognizer()
        guard let recognizer, recognizer.isAvailable else { throw failure("Speech recognition is unavailable for the current language.") }
        guard !localOnly || recognizer.supportsOnDeviceRecognition else {
            throw failure("On-device speech is unavailable. Check your language download or allow Apple online dictation.")
        }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                result = continuation
                do {
                    try capture(recognizer, localOnly: localOnly, id: id)
                } catch { finish(.failure(error)) }
            }
        } onCancel: {
            Task { @MainActor in if self.generation == id { self.stop() } }
        }
    }

    private func capture(_ recognizer: SFSpeechRecognizer, localOnly: Bool, id: UUID) throws {
        try audio.setCategory(.playAndRecord, mode: .default, options: [.allowBluetooth, .defaultToSpeaker])
        try audio.setActive(true)
        active = true
        let choice = UserDefaults.standard.string(forKey: "compass.audio.input") ?? ""
        if choice.isEmpty { try audio.setPreferredInput(nil) }
        else {
            let port: AVAudioSession.Port = choice == "phone" ? .builtInMic : .bluetoothHFP
            guard let preferred = audio.availableInputs?.first(where: { $0.portType == port }) else {
                throw failure("Selected microphone unavailable. Choose Automatic in Friday settings.")
            }
            try audio.setPreferredInput(preferred)
        }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard audio.isInputAvailable, format.channelCount > 0, format.sampleRate > 0 else {
            throw failure("No microphone input. Check the selected audio device.")
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = localOnly
        request.shouldReportPartialResults = true
        request.contextualStrings = ["Friday", "Compass", "my schedule tomorrow", "show my reminders", "run actions", "stop listening", "repeat proposal", "remove last action", "prioritize it", "repeat that", "speak slower", "speak faster", "confirm", "cancel"]
        route = audio.currentRoute.inputs.map { $0.portType.rawValue }.joined(separator: ", ")
        lastCapture = "Last input • " + route + " • " + String(format: "%.0f Hz", format.sampleRate)
        self.request = request
        self.engine = engine
        let delay = UserDefaults.standard.object(forKey:"compass.friday.pause") as? Double
        endpoint = VoiceEndpoint(silence:delay ?? 1.5)
        levels = Array(repeating: 0, count: 24)
        start = ProcessInfo.processInfo.systemUptime
        input.installTap(onBus: 0, bufferSize: 2048, format: format) { @Sendable [weak self] buffer, _ in
            request.append(buffer)
            guard let samples = buffer.floatChannelData?[0], buffer.frameLength > 0 else { return }
            var sum: Float = 0
            for i in 0..<Int(buffer.frameLength) { sum += samples[i] * samples[i] }
            let rms = sqrt(sum / Float(buffer.frameLength))
            Task { @MainActor in
                guard let self, self.generation == id, self.listening else { return }
                self.levels = Array(self.levels.dropFirst()) + [min(1, rms * 12)]
                let time = self.elapsed
                self.endpoint.observe(at: time, level: rms, changed: false)
            }
        }
        engine.prepare()
        try engine.start()
        listening = true
        task = recognizer.recognitionTask(with: request) { @Sendable [weak self] response, error in
            let words = response?.bestTranscription.formattedString
            let final = response?.isFinal == true
            Task { @MainActor in
                guard let self, self.generation == id, self.result != nil else { return }
                if let words, words != self.partial {
                    self.partial = words
                    let time = self.elapsed
                    self.endpoint.observe(at: time, level: 0, changed: true)
                }
                if final { self.completeTranscript() }
                else if let error { self.finish(.failure(error)) }
            }
        }
        timer = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .milliseconds(150)) } catch { return }
                guard let self, self.generation == id else { return }
                let time = self.elapsed
                let words = !self.partial.isEmpty
                switch self.endpoint.action(at: time, hasWords: words) {
                case .wait: break
                case .endAudio: self.endInput()
                case .finish: self.needsReview = true; self.completeTranscript()
                }
            }
        }
    }

    private func completeTranscript() {
        let text = partial.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.isEmpty { finish(.failure(failure("No speech detected. Tap the microphone to retry."))) }
        else { finish(.success(text)) }
    }
}
