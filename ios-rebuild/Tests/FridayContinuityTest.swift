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
        precondition(FridayContinuity.transcript(many).utf8.elementsEqual(transcript.utf8))
        precondition(FridayContinuity.transcript([]).isEmpty)
        precondition(FridayContinuity.reconcileDraft(saved:"café",current:"cafe\u{301}") == nil)
        precondition(FridayContinuity.reconcileDraft(saved:"pending",current:"") == "pending")
        precondition(FridayContinuity.reconcileDraft(saved:nil,current:"new") == "new")
        precondition(FridayContinuity.reconcileDraft(saved:"old",current:"new") == nil)
        precondition(FridayContinuity.reconcileDraft(saved:"old",current:"old") == "old")
        let large = FridayContinuity(key:"history",fingerprint:digest,turns:many)
        let archive = try JSONDecoder().decode(FridayContinuity.self,from:JSONEncoder().encode(large))
        precondition(archive.restore(key:"history",fingerprint:digest,text:transcript,allowContext:true) == many)
        precondition(archive.restore(key:"history",fingerprint:digest,text:text,allowContext:true) == nil)
        print("PASS • 4,097 persisted Unicode turns, legacy index and revoked consent after relaunch")
        let content = Data([8])
        let modern = FridayContinuity(key:"a",fingerprint:digest,turns:lines,historyEpoch:"active",transcriptDigest:content)
        let restored = try JSONDecoder().decode(FridayContinuity.self,from:JSONEncoder().encode(modern))
        let rotated = restored.restore(key:"a",fingerprint:Data([42]),text:text,allowContext:true,historyEpoch:"active",transcriptDigest:content)
        precondition(rotated?.map(\.text) == lines.map(\.text))
        precondition(rotated?.map(\.role) == lines.map(\.role))
        precondition(rotated?.allSatisfy(\.local) == true)
        precondition(restored.restore(key:"a",fingerprint:digest,text:text,allowContext:true,historyEpoch:"active",transcriptDigest:content) == lines)
        precondition(restored.restore(key:"a",fingerprint:digest,text:text,allowContext:true,historyEpoch:"active",transcriptDigest:Data([9])) == nil)
        precondition(restored.restore(key:"a",fingerprint:Data([5]),text:text,allowContext:true,historyEpoch:"active") == nil)
        precondition(restored.restore(key:"b",fingerprint:digest,text:text,allowContext:true,historyEpoch:"active",transcriptDigest:content) == nil)
        precondition(restored.restore(key:"a",fingerprint:digest,text:text,allowContext:true,historyEpoch:"revoked",transcriptDigest:content)?.allSatisfy(\.local) == true)
        let oldData = try JSONSerialization.jsonObject(with:data) as! [String:Any]
        precondition(oldData["transcriptDigest"] == nil)
        precondition(copy.restore(key:"a",fingerprint:Data([42]),text:text,allowContext:true,transcriptDigest:content) == nil)
        print("PASS • persisted provider rotation keeps exact local turns and denies inherited context")
        for source in [FridayContinuity.InputSource.mainDraft,.compactDraft,.independent] {
            for field in [FridayContinuity.InputSource.mainDraft,.compactDraft] {
                for accepted in [false,true] {
                    let expected = accepted && source == field
                    precondition(FridayContinuity.consumesDraft(source:source,field:field,current:"Confirm",submitted:"Confirm",accepted:accepted) == expected)
                    precondition(!FridayContinuity.consumesDraft(source:source,field:field,current:"typing",submitted:"Confirm",accepted:accepted))
                    precondition(!FridayContinuity.consumesDraft(source:source,field:field,current:"café",submitted:"cafe\u{301}",accepted:accepted))
                }
            }
        }
        let ids = [UUID(),UUID(),UUID(),UUID()]
        precondition(FridayContinuity.afterRemoval(ids:ids,savedTail:nil) { _ in true } == 4)
        precondition(FridayContinuity.afterRemoval(ids:ids,savedTail:UUID()) { _ in true } == 4)
        precondition(FridayContinuity.afterRemoval(ids:ids,savedTail:ids[0]) { $0 == 2 } == 2)
        precondition(FridayContinuity.afterRemoval(ids:ids,savedTail:ids[2]) { $0 == 2 } == 4)
        print("PASS • independent commands, in-flight edits and unsaved drafts protected, removed turns and orphaned answers excluded")
        copy.spans[0].count = Int.max
        precondition(copy.restore(key:"a",fingerprint:digest,text:text,allowContext:true) == nil)
        copy.spans[0].count = -1
        precondition(copy.restore(key:"a",fingerprint:digest,text:text,allowContext:true) == nil)
        print("PASS • conversation roles, injected separators, local-only turns, revocation, stale and malformed indexes")
    }
}
