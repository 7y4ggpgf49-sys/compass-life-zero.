import AVFoundation
import Speech

/// A separate input tap is active only during opted-in synthesized speech.
/// Recognition stays on device. The only signal leaving this type is an interruption.
@MainActor final class FridayInterruption {
    private let engine = AVAudioEngine()
    private let request = SFSpeechAudioBufferRecognitionRequest()
    private var task:SFSpeechRecognitionTask?
    private var installed = false
    private var fired = false

    func start(recognizer:SFSpeechRecognizer,output:String,interrupt:@escaping @MainActor () -> Void) throws {
        let node = engine.inputNode
        let route = AVAudioSession.sharedInstance().currentRoute
        if route.outputs.contains(where:{ $0.portType == .builtInSpeaker || $0.portType == .builtInReceiver }) {
            try node.setVoiceProcessingEnabled(true)
        }
        let format = node.outputFormat(forBus:0)
        guard format.channelCount > 0,format.sampleRate > 0 else { throw CancellationError() }
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.contextualStrings = ["Friday wait","Friday stop","Friday hold on","Friday let me talk"]
        node.installTap(onBus:0,bufferSize:1024,format:format) { @Sendable [request] buffer,_ in
            request.append(buffer)
        }
        installed = true
        try engine.start()
        task = recognizer.recognitionTask(with:request) { @Sendable [weak self] result,_ in
            guard let phrase = result?.bestTranscription.formattedString,
                  FridayDialogue.interruption(phrase,output:output) else { return }
            Task { @MainActor in
                guard let self,!self.fired,self.installed else { return }
                self.fired = true
                interrupt()
            }
        }
    }
    func stop() {
        guard installed else { return }
        installed = false
        engine.stop()
        engine.inputNode.removeTap(onBus:0)
        request.endAudio()
        task?.cancel()
        task = nil
    }
}
