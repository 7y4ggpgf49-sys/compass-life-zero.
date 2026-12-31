import Foundation
@main enum VerificationLedgerTest {
    static func main() throws {
        func item(_ id:String,_ revision:String = "1",_ deps:[String] = []) -> VerificationItem {
            .init(id:id,title:id,kind:"Button",source:"Fixture",revision:revision,route:nil,dependencies:deps)
        }
        var guided = VerificationLedger()
        try guided.install(GuidedChecks.items,build:"test")
        precondition(GuidedChecks.items.filter { $0.id.hasPrefix("guided.F19.") }.count == 40)
        for check in GuidedChecks.items {
            precondition(guided.verdict(check.id) == .untested && check.instruction.contains("test data") && !check.expected.isEmpty)
        }
        let rows = [item("read"),item("edit","1",["read"]),item("restore","1",["edit"]),item("prior")]
        var book = VerificationLedger()
        try book.install(rows,build:"54")
        book.active = "edit"
        book.record("read",.pass,method:"Local")
        book.record("edit",.fail,method:"User")
        book.record("restore",.pass,method:"User")
        book.record("unknown",.pass,method:"Local")
        book.setup["edit"] = .ready
        book = try JSONDecoder().decode(VerificationLedger.self,from:JSONEncoder().encode(book))
        precondition(book.active == "edit" && book.verdict("unknown") == .untested)
        let next = [item("read","2"),rows[1],rows[2],item("new")]
        try book.install(next,build:"55")
        precondition(book.changes.last?.modified == ["edit","read","restore"])
        precondition(book.changes.last?.removed == ["prior"] && book.changes.last?.added == ["new"])
        precondition(book.verdict("edit") == .fail && book.verdict("restore") == .retest)
        book.record("edit",.pass,method:"User")
        precondition(book.history["edit"]?.count == 2 && book.verdict("edit") == .pass)
        precondition(book.verdict("edit",now:Date().addingTimeInterval(31*86400)) == .retest)
        book.record("read",.running,method:"Local")
        precondition(book.verdict("read") == .retest)
        do { try book.install(next+[next[0]],build:"56"); fatalError() } catch {}
        precondition(book.build == "55" && book.setup["edit"] == .ready)
        let prior = book
        book.record("edit",.fail,method:"User")
        let replay = try book.mergeSnapshot(prior)
        precondition(replay == 0 && book.verdict("edit") == .fail)
        var blank = VerificationLedger()
        try blank.install(next,build:"55")
        let recovered = try blank.mergeSnapshot(prior)
        precondition(recovered > 0 && blank.verdict("edit") == .retest && blank.setup["edit"] == .partial)
        let duplicate = try blank.mergeSnapshot(prior)
        precondition(duplicate == 0)
        print("PASS • verification relaunch, stale passes, dependency changes, unknown IDs, removed features and interruption")
    }
}
