import Foundation

@main
enum FridayAlertTest {
    static func main() {
        var calendar = Calendar(identifier:.gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT:0)!
        let now = calendar.date(from:DateComponents(year:2026,month:3,day:7,hour:11))!
        func command(_ value: String) -> FridayAlertCommand? {
            FridayAlertCommand.parse(value,now:now,calendar:calendar)
        }
        precondition(command("Hey Friday, start a 15-minute timer.") == .timer(15,pomodoro:false))
        precondition(command("Set a focus timer for 2 hours") == .timer(120,pomodoro:false))
        precondition(command("Start a twenty five minute timer") == .timer(25,pomodoro:false))
        precondition(command("Start a Pomodoro") == .timer(25,pomodoro:true))
        precondition(command("Start a 45 minute Pomodoro") == .timer(45,pomodoro:true))
        precondition(command("Set a local reminder to stretch in 30 minutes") == .reminder("stretch",now.addingTimeInterval(1800),.once))
        precondition(command("Remind me to stretch daily at 4 PM") == .reminder("stretch",now.addingTimeInterval(18000),.daily))
        precondition(command("Set a weekly reminder to stretch at 4 PM") == .reminder("stretch",now.addingTimeInterval(18000),.weekly))
        precondition(command("Remind me to stretch every Monday at 4 PM") == .reminder("stretch",now.addingTimeInterval(190800),.weekly))
        precondition(command("Remind me to call Ben in 30 minutes") == nil)
        precondition(command("Explain timer settings") == nil)
        precondition(command("Add task buy a timer") == nil)
        for input in ["Start a timer for 181 minutes", "Start a timer for 0 minutes", "Set a timer for 15 seconds", "Set a local reminder to stretch", "Notify me to stretch at 5", "Set a local reminder to stretch daily weekly at noon", "Start a timer for 15 minutes then delete the task"] {
            guard case .clarify? = command(input) else { fatalError("Failed closed parsing for \(input)") }
        }
        print("Friday timer, Pomodoro, reminder and routing checks passed")
    }
}
