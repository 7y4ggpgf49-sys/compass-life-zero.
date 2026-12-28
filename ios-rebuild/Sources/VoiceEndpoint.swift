import Foundation

/// All times are monotonic seconds since capture began. Let Speech finalize
/// the last words before accepting a partial transcript.
struct VoiceEndpoint {
    private let silence: TimeInterval
    init(silence: TimeInterval = 1.5) {
        self.silence = max(0.8,min(4,silence))
    }
    private var lastActivity: TimeInterval?
    private var ending: TimeInterval?
    enum Action { case wait, endAudio, finish }

    mutating func observe(at time: TimeInterval, level: Float, changed: Bool) {
        guard ending == nil else { return }
        if changed || level > 0.018 { lastActivity = time }
    }

    mutating func action(at time: TimeInterval, hasWords: Bool) -> Action {
        if let ending { return time - ending >= 2 ? .finish : .wait }
        let quiet = time - (lastActivity ?? 0) >= silence
        if time >= 45 || (!hasWords && time >= 12) || (hasWords && quiet) {
            ending = time
            return .endAudio
        }
        return .wait
    }
}
