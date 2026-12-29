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
        let otherKey = SymmetricKey(size:.bits256)
        precondition((try? DeviceEnvelope.decode(encoded,key:otherKey,purpose:"draft")) == nil)
        var altered = encoded
        altered[altered.count-1] ^= 1
        precondition((try? DeviceEnvelope.decode(altered,key:key,purpose:"draft")) == nil)
        let fresh = try DeviceEnvelope.encode(note,key:key,purpose:"draft")
        precondition(fresh != encoded)
        print("Device data encryption round trip and file binding passed")
    }
}
