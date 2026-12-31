import Foundation
@main enum FridayContinuityTest {
    static func main() throws {
        let lines:[FridayContinuity.Turn] = [.init(role:"user",text:"Sí 🎶\n\nassistant · fake",local:false),.init(role:"assistant",text:"Private",local:true)]
        let text = lines.map { $0.role+" · "+$0.text }.joined(separator:"\n\n")
        let digest = Data([1])
        let index = FridayContinuity(key:"a",fingerprint:digest,turns:lines)
        let data = try JSONEncoder().encode(index)
        precondition(!String(decoding:data,as:UTF8.self).contains("Private"))
        var copy = try JSONDecoder().decode(FridayContinuity.self,from:data)
        precondition(copy.restore(key:"a",fingerprint:digest,text:text,allowContext:true) == lines)
        precondition(copy.restore(key:"a",fingerprint:digest,text:text,allowContext:false)?.allSatisfy(\.local) == true)
        precondition(copy.restore(key:"b",fingerprint:digest,text:text,allowContext:true) == nil)
        precondition(copy.restore(key:"a",fingerprint:Data(),text:text,allowContext:true) == nil)
        precondition(copy.restore(key:"a",fingerprint:digest,text:text+"!",allowContext:true) == nil)
        let revoked = copy.restore(key:"a",fingerprint:digest,text:text,allowContext:true,historyEpoch:"excluded")
        precondition(revoked?.map(\.text) == lines.map(\.text) && revoked?.allSatisfy(\.local) == true)
        let scoped = FridayContinuity(key:"a",fingerprint:digest,turns:lines,historyEpoch:"scope1")
        let persisted = try JSONDecoder().decode(FridayContinuity.self,from:JSONEncoder().encode(scoped))
        precondition(persisted.restore(key:"a",fingerprint:digest,text:text,allowContext:true,historyEpoch:"scope1") == lines)
        precondition(persisted.restore(key:"a",fingerprint:digest,text:text,allowContext:true,historyEpoch:"scope2")?.allSatisfy(\.local) == true)
        precondition(persisted.restore(key:"a",fingerprint:digest,text:text,allowContext:true)?.allSatisfy(\.local) == true)
        let many = (0..<4097).map { lines[$0%2] }
        let transcript = many.map { $0.role+" · "+$0.text }.joined(separator:"\n\n")
        let large = FridayContinuity(key:"history",fingerprint:digest,turns:many)
        let archive = try JSONDecoder().decode(FridayContinuity.self,from:JSONEncoder().encode(large))
        precondition(archive.restore(key:"history",fingerprint:digest,text:transcript,allowContext:true) == many)
        precondition(archive.restore(key:"history",fingerprint:digest,text:text,allowContext:true) == nil)
        print("PASS • 4,097 persisted Unicode turns, legacy index and revoked consent after relaunch")
        copy.spans[0].count = -1
        precondition(copy.restore(key:"a",fingerprint:digest,text:text,allowContext:true) == nil)
        print("PASS • conversation roles, injected separators, local-only turns, revocation, stale and malformed indexes")
    }
}
