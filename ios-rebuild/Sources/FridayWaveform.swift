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
    static func strength(decibels:Float) -> Float {
        guard decibels.isFinite else { return 0 }
        return min(1,max(0,pow(10,decibels/20) * 5))
    }
}
