import Foundation
@main enum Build11Test {
    static func main() throws {
        let aliases = try CommandAliases.parse(" # local\nStudy = Start a Pomodoro\nWater = set a local reminder to drink in 1 hour")
        precondition(aliases["study"] == "Start a Pomodoro")
        for invalid in ["yes = start a timer", "bad", "work = confirm", "work = start a timer then cancel","test = add task a\nTest = add task b"] {
            precondition((try? CommandAliases.parse(invalid)) == nil)
        }
        var retry = RetryPlan()
        let now = Date()
        for delay in [1,2,4,8,16,32,60,60] {
            retry.failed(now)
            precondition(!retry.ready(now))
            precondition(retry.ready(now.addingTimeInterval(Double(delay*60))))
            precondition(retry.next == now.addingTimeInterval(Double(delay*60)))
        }
        let saved = try JSONEncoder().encode(retry)
        let copy = try JSONDecoder().decode(RetryPlan.self,from:saved)
        precondition(copy == retry)
        for _ in 0..<4 { retry.failed(now) }
        precondition(retry.needsReview && !retry.ready(.distantFuture))
        var bad = RetryPlan(failures:Int.max)
        bad.failed(now)
        precondition(bad.needsReview && !bad.ready(.distantFuture))
        precondition(RetryPlan().ready(now))
        print("Local aliases, duplicate rules, confirmation guards and workflow recovery passed")
    }
}
