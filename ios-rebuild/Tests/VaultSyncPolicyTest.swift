import Foundation

@main
enum VaultSyncPolicyTest {
    static func main() throws {
        let now = Date(timeIntervalSince1970:1_800_000_000)
        func refresh(_ flags: [Bool]) -> Bool {
            VaultSyncPolicy.mayRefresh(enabled:flags[0],inBackground:flags[1],protectedData:flags[2],
                                       unlockedView:flags[3],pendingReview:flags[4],queued:flags[5])
        }
        let permitted = [true,true,true,false,false,false]
        precondition(refresh(permitted))
        for index in permitted.indices {
            var disabled = permitted
            disabled[index].toggle()
            precondition(!refresh(disabled))
        }
        func due(_ minutes: Int, _ last: Date?, _ attempted: Date?) -> Bool {
            VaultSyncPolicy.due(minutes: minutes, lastSync: last, lastAttempt: attempted, now: now)
        }
        precondition(!due(0,nil,nil) && !due(-1,nil,nil) && !due(3,nil,nil))
        precondition(due(2,nil,nil) && due(2,now.addingTimeInterval(-120),nil))
        precondition(!due(2,now.addingTimeInterval(-119),nil))
        precondition(!due(2,now.addingTimeInterval(-125),now))
        precondition(VaultSyncPolicy.validCode("012345") && VaultSyncPolicy.validCode("12345678"))
        for invalid in ["", "01234", "12345a", "12345678901", "123456 ", "１２３４５６"] {
            precondition(!VaultSyncPolicy.validCode(invalid))
        }
        precondition(VaultLogGroup.group(for:"Chat archive") == nil)
        precondition(VaultLogGroup.group(for:"Income",sourceID:"import") == nil)
        precondition(VaultLogGroup.group(for:"Mood (1–10)") == .wellness)
        precondition(VaultLogGroup.group(for:"Projects") == .notes)
        precondition(VaultLogGroup.group(for:"Learning (min)") == .focus)
        let id = UUID()
        func entry(_ category: String, _ amount: Int) -> VaultLogEntry {
            VaultLogEntry(id:id,created:now,category:category,note:"",amount:amount)
        }
        let item = entry("Income",1234)
        let other = entry("Expense",200)
        precondition(!item.included(in:[]) && item.included(in:[.cash]))
        precondition(VaultLogGroup.preserve(item.key,enabled:[.journal]))
        precondition(!VaultLogGroup.preserve(item.key,enabled:[.cash]))
        precondition(VaultLogEntry.validSnapshot(version:1,hasDrafts:false,logs:nil))
        precondition(VaultLogEntry.validSnapshot(version:2,hasDrafts:true,logs:nil))
        precondition(!VaultLogEntry.validSnapshot(version:2,hasDrafts:true,logs:[item]))
        precondition(VaultLogEntry.validSnapshot(version:3,hasDrafts:false,logs:[item]))
        precondition(VaultLogEntry.validSnapshot(version:3,hasDrafts:true,logs:[]))
        precondition(!VaultLogEntry.validSnapshot(version:3,hasDrafts:true,logs:nil))
        precondition(!VaultLogEntry.validSnapshot(version:3,hasDrafts:true,logs:[item,other]))
        precondition(!VaultLogEntry.validSnapshot(version:4,hasDrafts:true,logs:[]))
        precondition(!entry("Chat archive",0).valid && !entry("Journal",1).valid)
        precondition(!entry("Mood (1–10)",11).valid && !entry("Expense",-1).valid)
        precondition(VaultSyncPolicy.requiresReview(phone:item,cloud:other,known:false,removed:false))
        precondition(VaultSyncPolicy.requiresReview(phone:nil,cloud:item,known:true,removed:false))
        precondition(VaultSyncPolicy.requiresReview(phone:item,cloud:nil,known:false,removed:true))
        precondition(!VaultSyncPolicy.requiresReview(phone:item,cloud:item,known:true,removed:false))
        precondition(!VaultSyncPolicy.requiresReview(phone:nil,cloud:item,known:false,removed:false))
        let signature = VaultLogEntry.Signature(created:now,category:"Income",note:"",amount:1234)
        var pool = VaultLogEntry.Unclaimed(cloud:[item],known:[],local:[])
        precondition(pool.claim(.init(created:now,category:"Income",note:"different",amount:1234)) == nil)
        precondition(pool.claim(signature) == item.id)
        precondition(pool.claim(signature) == nil)
        var known = VaultLogEntry.Unclaimed(cloud:[item],known:[item.key],local:[])
        var existing = VaultLogEntry.Unclaimed(cloud:[item],known:[],local:[item.id])
        precondition(known.claim(signature) == nil && existing.claim(signature) == nil)
        let encoded = try JSONEncoder().encode(item)
        let decoded = try JSONDecoder().decode(VaultLogEntry.self, from:encoded)
        precondition(decoded == item)
        precondition(RecoveryComparison.missing(["a","a","b"],among:["b","a","a"]) == 0)
        precondition(RecoveryComparison.missing(["a","b","b"],among:["b","a","a"]) == 1)
        precondition(RecoveryComparison.missing(["a","a"],among:["a"]) == 1)
        precondition(RecoveryComparison.missing(["a"],among:["b","a"]) == 0)
        precondition(RecoveryComparison.scheduleAmount("Specialist schedule",7) == -8)
        precondition(RecoveryComparison.scheduleAmount("Specialist schedule",-8) == -8)
        precondition(RecoveryComparison.scheduleAmount("Expense",7) == 7)
    }
}
