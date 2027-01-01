import Foundation
@main enum VerificationLedgerTest {
    static func main() throws {
        func item(_ id:String,_ revision:String = "1",_ deps:[String] = []) -> VerificationItem {
            .init(id:id,title:id,kind:"Button",source:"Fixture",revision:revision,route:nil,dependencies:deps)
        }
        // Simulate worst-case ordering, a cycle, deletion and a new build
        // without touching the installed device database.
        var scope = VerificationLedger()
        var chain:[VerificationItem] = []
        for i in (0..<4096).reversed() {
            let dependencies:[String] = i == 0 ? [] : ["q"+String(i-1)]
            chain.append(item("q"+String(i),"1",dependencies))
        }
        chain += [item("a","1",["b"]),item("b","1",["a"]),item("stable")]
        try scope.install(chain,build:"83")
        for row in chain { scope.record(row.id,.pass,method:"Local") }
        let before = scope.counts(chain.map(\.id))
        precondition(before[.pass] == chain.count)
        chain[4095] = item("q0","2")
        chain[4096] = item("a","1",["b","q1"])
        try scope.install(chain,build:"83")
        precondition(scope.changes.last?.modified.count == chain.count-1)
        precondition(scope.counts(chain.map(\.id))[.retest] == chain.count-1)
        precondition(scope.verdict("stable") == .pass)
        chain.removeLast()
        chain.append(item("added"))
        try scope.install(chain,build:"84")
        scope = try JSONDecoder().decode(VerificationLedger.self,from:JSONEncoder().encode(scope))
        precondition(scope.history["stable"]?.last?.build == "83")
        precondition(scope.changes.last?.removed == ["stable"] && scope.changes.last?.added == ["added"])
        precondition(scope.verdict("added") == .untested && scope.changes.count == 3)
        precondition(scope.counts(chain.map(\.id)).values.reduce(0,+) == chain.count)
        print("PASS • reverse 4096-node chain, cycle, scoped retest, dynamic counts and preserved upgrade evidence")
        var stats = LatencyDistribution()
        precondition(stats.summary == "no samples")
        stats.add(lower:0,upper:99,count:2,limit:100)
        stats.add(lower:99,upper:101,count:3,limit:100)
        stats.add(lower:100,upper:200,count:4,limit:100)
        stats.add(lower:20,upper:1,count:500,limit:100)
        precondition(stats.below == 2 && stats.uncertain == 3 && stats.over == 4)
        precondition(StorageExercise(seconds:31,build:"81",batch:32,rendering:false) == nil)
        for duration in StorageExercise.durations {
            var exercise = StorageExercise(seconds:duration,build:"81",batch:32,rendering:false)!
            exercise.record(remaining:duration-1,storeMS:14,gapMS:201,memoryMB:73,thermal:1)
            var resumed = try JSONDecoder().decode(StorageExercise.self,from:JSONEncoder().encode(exercise))
            precondition(!resumed.resume(on:"82"))
            precondition(resumed.resume(on:"81") && resumed.key == "duration."+String(duration))
            precondition(resumed.result(completed:false,failed:false) == .blocked)
            for _ in 0..<(duration / exercise.interval) {
                exercise.record(remaining:0,storeMS:10,gapMS:15,memoryMB:61,thermal:0)
                resumed.record(remaining:0,storeMS:10,gapMS:15,memoryMB:nil,thermal:0)
            }
            precondition(resumed.maxGapMS == 201 && resumed.maxMemoryMB == 73)
            precondition(resumed.result(completed:true,failed:false) == .retest)
            precondition(exercise.result(completed:true,failed:false) == .pass)
            precondition(exercise.result(completed:true,failed:true) == .fail)
        }
        precondition(item("guided.face").humanPassRestriction != nil)
        precondition(item("guided.F19.29").humanPassRestriction == nil)
        precondition(GuidedChecks.items.filter { $0.kind == "Presence review" && GuideSession.userFacing($0) }.count == 40)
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
