import Foundation

// Run against production VerificationLedger.swift in an isolated process.
@main enum RetestPolicyTest {
    static func main() throws {
        let ids = ["current","interrupted","expired","changed","dependent","blocked","failed","restored"]
        func items(_ revision:String) -> [VerificationItem] {
            ids.map { id in
                VerificationItem(id:id,title:id,kind:"Diagnostic",source:"Isolated",
                                 revision:id == "changed" ? revision : "1",route:nil,
                                 dependencies:id == "dependent" ? ["changed"] : [])
            }
        }
        var book = VerificationLedger()
        try book.install(items("1"),build:"86")
        let now = Date()
        for key in ["current","changed","dependent"] { book.record(key,.pass,method:"Fixture",date:now) }
        book.record("interrupted",.running,method:"Fixture")
        book.record("expired",.pass,method:"Fixture",date:now.addingTimeInterval(-30*86400))
        book.record("blocked",.blocked,method:"Fixture")
        book.record("failed",.fail,method:"Fixture")
        precondition(book.verdict("expired",now:now) == .pass)
        let check = now.addingTimeInterval(1)
        precondition(book.verdict("expired",now:check) == .retest)
        try book.install(items("2"),build:"86")
        book = try JSONDecoder().decode(VerificationLedger.self,from:JSONEncoder().encode(book))
        for id in ["interrupted","changed","dependent","expired"] {
            precondition(book.verdict(id,now:check) == .retest)
        }
        precondition(book.verdict("current",now:check) == .pass)
        precondition(book.verdict("restored") == .untested)
        print("PASS • interruption, 30-day boundary, revision and dependent retests after reload")
        var backup = VerificationLedger()
        try backup.install(items("1"),build:"85")
        for key in ["restored","failed","blocked"] { backup.record(key,.pass,method:"Prior") }
        let merged = try book.mergeSnapshot(backup)
        let repeated = try book.mergeSnapshot(backup)
        precondition(merged == 3 && repeated == 0)
        precondition(book.verdict("restored") == .retest)
        precondition(book.verdict("failed") == .fail && book.verdict("blocked") == .blocked)
        print("PASS • recovered passes require retesting, repeated merge is idempotent and cannot replace failures or blockers")
        book.record("restored",.pass,method:"Rerun")
        precondition(book.verdict("restored") == .pass)
        try book.install(items("2"),build:"next-fixture")
        for key in ["current","restored"] {
            precondition(book.verdict(key) == .retest && book.history[key]?.last?.build == "86")
        }
        print("PASS • successful retest accepted only for its own build, previous evidence preserved")
    }
}
