import Foundation
@main enum FridayWaveformTest {
    static func main() {
        let stream = FridayWaveform()
        let input:[Int16] = [0,5000,-5000,0]
        input.withUnsafeBufferPointer { stream.append($0,rate:22050) }
        precondition(!stream.ready && stream.data() == nil)
        stream.finish()
        precondition(stream.data()?.count == 52)
        precondition(stream.data()?.suffix(8) == input.withUnsafeBytes { Data($0) })
        precondition(FridayWaveform.strength(decibels:-110) < 0.001)
        precondition(FridayWaveform.strength(decibels:-18) > FridayWaveform.strength(decibels:-30))
        precondition(FridayWaveform.strength(decibels:0) == 1)
        precondition(stream.brightness(at:0) > 0)
        precondition(stream.brightness(at:1) == 0 && stream.brightness(at:.nan) == 0)
        stream.reject()
        precondition(stream.data() == nil)
        print("Speech PCM and audio response checks passed")
    }
}
