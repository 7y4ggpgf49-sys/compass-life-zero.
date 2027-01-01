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
        let origin = "https://compass.example"
        func eligible(_ text:String = "Hello",server:String = "https://compass.example",
                      consent:String? = "https://compass.example",voice:String = "bf_emma",
                      local:Bool = false,limited:Bool = false) -> Bool {
            FridaySpeechPolicy.eligible(text:text,origin:server,consent:consent,voice:voice,
                                         localOnly:local,constrained:limited)
        }
        precondition(eligible() && eligible("I’m Friday.",voice:"bf_isabella"))
        precondition(!eligible(consent:nil) && !eligible(consent:origin+"/other"))
        precondition(!eligible(local:true) && !eligible(limited:true))
        for invalid in ["http://compass.example","https://user@compass.example",origin+"/folder",origin+"?param"] {
            precondition(!eligible(server:invalid,consent:invalid))
        }
        precondition(!eligible(voice:"other") && !eligible(String(repeating:"a",count:211)))
        precondition(!eligible("") && !eligible("😊"))
        precondition(FridaySpeechPolicy.rate(text:"Hi?",speed:1,expression:1) > 1)
        precondition(FridaySpeechPolicy.rate(text:"Hi",speed:2,expression:1) == 1.25)
        precondition(FridaySpeechPolicy.rate(text:"Hi",speed:0,expression:0) == 0.75)
        for invalid in [Data(),Data(count:4800),Data(repeating:1,count:4801),Data(repeating:1,count:960002)] {
            precondition(FridaySpeechPolicy.waveform(invalid) == nil)
        }
        let speech = Data(repeating:1,count:4800)
        let wav = FridaySpeechPolicy.waveform(speech)?.data()
        precondition(wav?.suffix(speech.count) == speech)
        precondition(wav?.count == speech.count+44)
        print("PASS • speech PCM, adaptive rate, opt-in, origin, local-only and resource checks")
    }
}
