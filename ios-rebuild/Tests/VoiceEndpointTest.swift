import Foundation

@main
enum VoiceEndpointTest {
    static func main() {
        var detector = VoiceEndpoint()
        detector.observe(at: 1, level: 0, changed: true)
        detector.observe(at: 2, level: 0.1, changed: false)
        precondition(detector.action(at: 3, hasWords: true) == .wait)
        precondition(detector.action(at: 3.5, hasWords: true) == .endAudio)
        precondition(detector.action(at: 4, hasWords: true) == .wait)
        precondition(detector.action(at: 5.5, hasWords: true) == .finish)
        var silence = VoiceEndpoint()
        precondition(silence.action(at: 11, hasWords: false) == .wait)
        precondition(silence.action(at: 12, hasWords: false) == .endAudio)
        var noise = VoiceEndpoint()
        noise.observe(at: 45, level: 1, changed: false)
        precondition(noise.action(at: 45, hasWords: true) == .endAudio)
        var patient = VoiceEndpoint(silence: 4)
        patient.observe(at: 1, level: 0, changed: true)
        precondition(patient.action(at: 4, hasWords: true) == .wait)
        precondition(patient.action(at: 5, hasWords: true) == .endAudio)
        print("Nine voice endpoint checks passed")
    }
}
