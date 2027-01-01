import Foundation

/// A bounded, in-memory, mono PCM stream. No spoken content goes to disk.
final class FridayWaveform: @unchecked Sendable {
    private let lock = NSLock()
    private var bytes = Data()
    private var hz = 0
    private var closed = false
    private var failed = false
    var ready:Bool { lock.withLock { closed || failed } }
    func reject() { lock.withLock { failed = true } }
    func finish() { lock.withLock { closed = true } }
    func append(_ samples:UnsafeBufferPointer<Int16>,rate:Int) {
        lock.withLock {
            guard !failed,!closed else { return }
            guard (8000...96000).contains(rate), (hz == 0 || rate == hz), bytes.count + samples.count * 2 <= 8_000_000 else {
                failed = true
                return
            }
            hz = rate
            samples.withMemoryRebound(to:UInt8.self) { chunk in bytes.append(contentsOf:chunk) }
        }
    }
    func data() -> Data? {
        lock.withLock {
            guard closed,!failed,!bytes.isEmpty else { return nil }
            var result = Data("RIFF".utf8)
            func add<T:FixedWidthInteger>(_ integer:T) {
                withUnsafeBytes(of:integer.littleEndian) { result.append(contentsOf:$0) }
            }
            add(UInt32(36+bytes.count))
            result.append(Data("WAVEfmt ".utf8))
            add(UInt32(16)); add(UInt16(1)); add(UInt16(1))
            add(UInt32(hz)); add(UInt32(hz*2)); add(UInt16(2)); add(UInt16(16))
            result.append(Data("data".utf8)); add(UInt32(bytes.count)); result.append(bytes)
            return result
        }
    }
    // Zero crossings in the 20 ms PCM window currently heard. A spectral
    // brightness cue, not a phoneme prediction.
    func brightness(at time:Double) -> Double {
        lock.withLock {
            guard closed,!failed,hz > 0,time.isFinite,time >= 0,time <= Double(bytes.count/2)/Double(hz) else { return 0 }
            let begin = Int(time*Double(hz))
            let end = min(bytes.count/2,begin+hz/50)
            guard end > begin+2 else { return 0 }
            return bytes.withUnsafeBytes { (raw:UnsafeRawBufferPointer) -> Double in
                var previous = 0, crossings = 0
                for i in begin..<end {
                    let x = Int(raw.loadUnaligned(fromByteOffset:i*2,as:Int16.self))
                    if abs(x) < 120 { continue }
                    if x*previous < 0 { crossings += 1 }
                    previous = x
                }
                return min(1,Double(crossings)*Double(hz)/Double(end-begin)/6000)
            }
        }
    }
    static func strength(decibels:Float) -> Float {
        guard decibels.isFinite else { return 0 }
        return min(1,max(0,pow(10,decibels/20) * 5))
    }
}

/// A server may only synthesize a short answer it just generated itself.
/// No automatic upload of stored chat, local tool output or agent messages.
enum FridaySpeechPolicy {
    static let originKey = "friday.speech.kokoroOrigin"
    static let voiceKey = "friday.speech.kokoroVoice"
    static let voices = ["bf_emma","bf_isabella"]
    static let media = "audio/x-compass-s16le-24000"
    static func eligible(text:String, origin:String, consent:String?, voice:String,
                         localOnly:Bool, constrained:Bool) -> Bool {
        guard !localOnly, !constrained, origin == consent, voices.contains(voice),
              let url = URLComponents(string:origin), url.scheme == "https",
              url.host?.isEmpty == false, url.user == nil, url.password == nil,
              url.path.isEmpty, url.query == nil, url.fragment == nil,
              text.utf16.count <= 210, text.contains(where: { $0.isLetter }),
              text.unicodeScalars.allSatisfy({ $0.value < 0x0250 || (0x2000...0x206f).contains($0.value) }) else { return false }
        return true
    }
    static func rate(text:String, speed:Float, expression:Float) -> Float {
        let cadence:Float = text.count > 90 ? -0.045 : text.hasSuffix("?") ? 0.035 : 0.02
        return min(1.25,max(0.75,speed+expression*cadence))
    }
    static func waveform(_ pcm:Data) -> FridayWaveform? {
        guard (4800...960000).contains(pcm.count), pcm.count.isMultiple(of:2),
              pcm.contains(where:{$0 != 0}) else { return nil }
        let waveform = FridayWaveform()
        pcm.withUnsafeBytes { raw in
            let samples = raw.bindMemory(to:Int16.self)
            waveform.append(samples,rate:24000)
        }
        waveform.finish()
        return waveform
    }
}
