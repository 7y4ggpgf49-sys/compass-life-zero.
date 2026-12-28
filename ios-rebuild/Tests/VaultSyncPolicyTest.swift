import Foundation

@main
enum VaultSyncPolicyTest {
    static func main() {
        let now = Date()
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
    }
}
