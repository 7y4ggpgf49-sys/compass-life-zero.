import Foundation
@main enum AccessProbeTest {
    static func main() {
        func verified(_ result:AccessProbe.Outcome) -> Bool {
            if case .verified = result { return true }
            return false
        }
        precondition(verified(AccessProbe.response("COMPASS_READY\n")))
        precondition(!verified(AccessProbe.response("not COMPASS_READY")))
        precondition(Set(AccessProbe.allCases.map(\.code)).count == AccessProbe.allCases.count)
        for mode in ["sandbox","production","unknown"] {
            for links in 0...1 {
                for accounts:Int? in [nil,0,2] {
                    let outcome = AccessProbe.bankResult(mode:mode,links:links,accounts:accounts)
                    precondition(verified(outcome) == (mode == "production" && links > 0 && accounts == 2))
                }
            }
        }
        for code in [401,403,429,500,503,-1001] { precondition(!verified(AccessProbe.error(code))) }
        precondition(!verified(AccessProbe.authorization(false)) && verified(AccessProbe.authorization(true)))
        precondition(AccessProbe.explain(502,provider:401).description.contains("authorization"))
        precondition(AccessProbe.explain(404,provider:nil).description.contains("deployment"))
        precondition(AccessProbe.explain(-1001,provider:nil).description.contains("timed out"))
        precondition(AccessProbe.gmail.guidance("sensitive input").isEmpty)
        precondition(AccessProbe.bank.guidance("liveOff").contains("disabled"))
        print("Account verification state and failure handling passed")
    }
}
