import Foundation
import CryptoKit

@main enum EnvelopeTest {
    static func main() throws {
        let key = SymmetricKey(size:.bits256)
        let note = Data("synthetic private draft".utf8)
        let encoded = try DeviceEnvelope.encode(note,key:key,purpose:"draft")
        let loaded = try DeviceEnvelope.decode(encoded,key:key,purpose:"draft")
        precondition(loaded == note && encoded != note)
        precondition((try? DeviceEnvelope.decode(encoded,key:key,purpose:"other")) == nil)
        precondition((try? DeviceEnvelope.decode(Data(encoded.dropLast()),key:key,purpose:"draft")) == nil)
        print("Device data encryption round trip and file binding passed")
    }
}
