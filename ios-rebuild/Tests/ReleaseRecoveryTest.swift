import Foundation
@main enum Test {
    static func main() throws {
        let sites = try JSONDecoder().decode([VerificationItem].self,from:Data(contentsOf:URL(fileURLWithPath:"Sources/VerificationInventory.json")))
        let items = sites + VerificationCatalog.supplemental()
        let identifiers = Set(items.map(\.id))
        precondition(identifiers.count == items.count)
        for test in items { precondition(Set(test.dependencies).isSubset(of:identifiers)) }
        print("Inventory",items.count,"checks including",LifeSchema.fields.count,"Life Setup fields,",ConnectionAdapter.allCases.count,"adapters and",CrewRole.catalog.count,"agents")
        let data = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:data) }
        let start = Date()
        var ledger = VerificationLedger()
        try ledger.install(items,build:"fixtureA")
        let privateNote = "PRIVATE-FIXTURE-SHOULD-NOT-LEAK"
        for i in 0..<3 {
            for (n,x) in items.enumerated() {
                ledger.record(x.id, n % 3 == 0 ? .pass : n % 3 == 1 ? .blocked : .fail,method:"User",evidence:privateNote,comment:privateNote)
            }
            try JSONEncoder().encode(ledger).write(to:data,options:.atomic)
            let snapshot = try JSONDecoder().decode(VerificationLedger.self,from:Data(contentsOf:data))
            let count = try ledger.mergeSnapshot(snapshot)
            precondition(count==0 && snapshot.history.values.allSatisfy{$0.count == i+1})
            ledger = snapshot
        }
        try ledger.install(items,build:"fixtureB")
        let results = ledger.counts(items.map(\.id))
        let third = items.count/3,blocked = (items.count+1)/3
        precondition(results[.pass]==nil && results[.retest]==(items.count+2)/3 && results[.blocked]==blocked && results[.fail]==third)
        let directive = try VerificationReport(items:items,book:ledger,setup:[:],directive:true)
        let json = try directive.json(), text = try directive.text()
        precondition(directive.entries.count == third+blocked && !text.contains(privateNote) && !String(decoding:json,as:UTF8.self).contains(privateNote))
        print("PASS | \(items.count*3) isolated results, 3 atomic JSON round trips, upgrade invalidation, deduplication, \(directive.entries.count) failure or blocked entries, no private canary in either report",Date().timeIntervalSince(start))
        let turns = (0..<2048).map { n in FridayContinuity.Turn(role:n%2==0 ? "assistant" : "user",text:"👩🏽‍🚀 ð • \(n)\n\nuser · cue",local:n%4==0) }
        let transcript = turns.map { $0.role+" · "+$0.text }.joined(separator:"\n\n")
        let index = FridayContinuity(key:"fixture",fingerprint:Data([1]),turns:turns)
        let copy = try JSONDecoder().decode(FridayContinuity.self,from:JSONEncoder().encode(index))
        precondition(copy.restore(key:"fixture",fingerprint:Data([1]),text:transcript,allowContext:true)==turns)
        precondition(copy.restore(key:"fixture",fingerprint:Data([2]),text:transcript,allowContext:true)==nil)
        precondition(copy.restore(key:"fixture",fingerprint:Data([1]),text:transcript,allowContext:false)?.allSatisfy{$0.local} == true)
        print("PASS | 2,048 Unicode turns, changed fingerprint and sharing disabled")
    }
}
