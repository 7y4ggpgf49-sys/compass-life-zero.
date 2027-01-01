import Foundation
precondition(LocalIntent.parse("My day!") == .today)
precondition(LocalIntent.parse("Remember: coffee") == .memory("coffee"))
precondition(LocalIntent.parse("Create tasks for tomorrow: Gym; Work") == .tasks(["Gym","Work"],true))
precondition(LocalIntent.parse("add task") == .help)
precondition(LocalIntent.parse("Add goal Save") == .goal("Save"))
precondition(LocalIntent.parse("What is tomorrow?") == .online)
precondition(LocalIntent.parse("Remembering you") == .online)
precondition(LocalIntent.parse("create tasks " + String(repeating:"x;",count:31)) == .help)
precondition(LocalIntent.parse("What’s my schedule tomorrow?") == .agenda(.tomorrow))
precondition(LocalIntent.parse("What's on my schedule?") == .agenda(.today))
precondition(LocalIntent.parse("Tomorrow’s appointments") == .agenda(.tomorrow))
precondition(LocalIntent.parse("Do I have any meetings today?") == .agenda(.today))
precondition(LocalIntent.parse("Read my reminders tomorrow.") == .reminders(.tomorrow))
precondition(LocalIntent.parse("List events for the next seven days") == .agenda(.week))
precondition(LocalIntent.parse("Remember my schedule tomorrow") == .memory("my schedule tomorrow"))
precondition(LocalIntent.parse("Explain calendar algorithms") == .online)
var calendar = Calendar(identifier: .gregorian)
calendar.timeZone = TimeZone(identifier: "America/New_York")!
let saturday = calendar.date(from: DateComponents(year: 2026, month: 3, day: 7, hour: 22))!
let sunday = AgendaPeriod.tomorrow.interval(now: saturday, calendar: calendar)!
precondition(sunday.duration == 23 * 3600)
precondition(calendar.component(.day, from: sunday.end) == 9)
precondition(LocalIntent.parse("What do you remember about coffee?") == .recall("coffee"))
precondition(LocalIntent.parse("Recall my car") == .recall("my car"))
print("Passed 18 command and 2 day-boundary checks")
func spoken(_ input: String) -> SpokenAction? {
    SpokenAction.parse(input,now:saturday,calendar:calendar)
}
let tomorrowFive = calendar.date(bySettingHour:17,minute:0,second:0,of:sunday.start)!
precondition(spoken("Friday, please add a task to buy milk tomorrow at 5 PM.") == .task("buy milk",tomorrowFive))
precondition(spoken("Remind me to call Alex in 30 minutes") == .reminder("call Alex",saturday.addingTimeInterval(1800)))
precondition(spoken("Schedule dentist tomorrow at 5 PM for 45 minutes") == .event("dentist",tomorrowFive,45))
precondition(spoken("Mark buy milk as done") == .finish("buy milk"))
precondition(spoken("Don't add a task") == nil)
if case .clarify? = spoken("Remind me to eat at 4") {} else { fatalError("Ambiguous time") }
print("Passed voice action checks")
precondition(spoken("Move task buy milk to tomorrow at 5 PM") == .move("buy milk",tomorrowFive))
if case .clarify? = spoken("Move task buy milk to nonsense tomorrow at 5 PM") {} else { fatalError("Ambiguous rescheduling") }
precondition(VoiceJournal.parse("I spent $12.50 on lunch") == .record("Expense",1250,"lunch"))
precondition(VoiceJournal.parse("Log 12 ounces of water") == .record("Water (oz)",12,""))
precondition(VoiceJournal.parse("I earned 50 dollars from work") == .record("Income",5000,"work"))
precondition(VoiceJournal.parse("Did I spend 20 dollars?") == nil)
print("Passed rescheduling and spoken journal checks")
let nodeA = UUID(), nodeB = UUID(), nodeC = UUID(), nodeD = UUID()
var graph = [nodeA:[nodeB,nodeC], nodeB:[nodeD], nodeC:[nodeD]]
let ancestors = try TaskDependencies.ancestors(of:nodeA,links:graph)
precondition(ancestors == Set([nodeB,nodeC,nodeD]))
graph[nodeD] = [nodeA]
precondition((try? TaskDependencies.ancestors(of:nodeA,links:graph)) == nil)
precondition(spoken("Friday, complete goal Read more") == .finishGoal("Read more"))
precondition(spoken("Check in for habit Walk") == .checkIn("Walk"))
precondition(spoken("Prioritize my task Book tickets") == .prioritize("Book tickets"))

var rules = RoutinePolicy()
rules.after = nodeA
rules.waitForPrevious = true
rules.previous = [nodeB,nodeC]
let previousRun = saturday.addingTimeInterval(-120)
let prerequisiteRun = saturday.addingTimeInterval(-60)
let serialized = try JSONEncoder().encode(rules)
let recovered = try RoutinePolicy.read(serialized)
precondition(recovered.waiting(now:saturday,last:previousRun,priorRun:prerequisiteRun,completed:[nodeB,nodeC],calendar:calendar) == nil)
precondition(recovered.waiting(now:saturday,last:previousRun,priorRun:previousRun,completed:[nodeB,nodeC],calendar:calendar) != nil)
precondition(recovered.waiting(now:saturday,last:previousRun,priorRun:prerequisiteRun,completed:[nodeB],calendar:calendar) != nil)
rules.allowedDays = [2,3,4,5,6]
precondition(rules.waiting(now:saturday,last:previousRun,priorRun:prerequisiteRun,completed:[nodeB,nodeC],calendar:calendar) != nil)
rules.spacing = 0
let invalidPolicy = try JSONEncoder().encode(rules)
precondition((try? RoutinePolicy.read(invalidPolicy)) == nil)
rules.spacing = 15
rules.trigger = .expenses
rules.threshold = 25
let activityRule = try RoutinePolicy.read(JSONEncoder().encode(rules))
precondition(activityRule == rules)
precondition(!RoutineEvent.expenses.reached(2499, threshold:25))
precondition(RoutineEvent.expenses.reached(2500, threshold:25))
precondition(RoutineEvent.done.reached(2, threshold:2))
rules.threshold = 0
precondition((try? RoutinePolicy.read(JSONEncoder().encode(rules))) == nil)

func spokenBatch(_ input: String) -> [SpokenAction]? {
    VoiceJournal.batch(input, now: saturday, calendar: calendar)
}
precondition(spokenBatch("Friday, run actions log 12 ounces of water, then check in for habit Walk and then add a task to buy milk tomorrow at 5 PM.") == [
    .record("Water (oz)", 12, ""), .checkIn("Walk"), .task("buy milk", tomorrowFive)
])
precondition(spokenBatch("Add task Review then prioritize task Review") == [.task("Review", saturday.addingTimeInterval(3600)), .prioritize("Review")])
precondition(spokenBatch("Run actions complete goal Read; move task buy milk to tomorrow at 5 PM") == [.finishGoal("Read"), .move("buy milk", tomorrowFive)])
precondition(spokenBatch("Run actions log 8 oz water then confirm") == [])
precondition(spokenBatch("Run actions add task Laundry then schedule dentist tomorrow at 5 PM") == [])
precondition(spokenBatch("Run actions complete task Laundry then remind me to call in 30 minutes") == [])
precondition(spokenBatch("Run actions log 8 oz water then log 8 oz water") == [])
precondition(spokenBatch("Run actions log 8 oz water then send mail") == [])
precondition(spokenBatch("Run actions add task a; add task b; add task c; add task d; add task e; add task f")?.count == 6)
precondition(spokenBatch("Explain what happens then") == nil)
precondition(spokenBatch("Add task Review") == nil)
print("Passed mixed Friday command parsing and rejection checks")
let longBatch = (1...20).map { "add task Item \($0)" }.joined(separator: "; ")
precondition(spokenBatch("Run actions " + longBatch)?.count == 20)
precondition(spokenBatch("Run actions " + longBatch + "; add task Extra") == [])
precondition(spokenBatch("Add task Review then prioritize it") == [.task("Review", saturday.addingTimeInterval(3600)), .prioritize("Review")])
precondition(spokenBatch("Run actions log 8 oz water then prioritize it") == [])

var recurrenceCalendar = Calendar(identifier:.gregorian)
recurrenceCalendar.timeZone = TimeZone(identifier:"America/New_York")!
let januaryDue = recurrenceCalendar.date(from:DateComponents(year:2024,month:1,day:31,hour:9))!
let leapDue = TaskCadence.nextMonth(from:januaryDue,after:januaryDue,calendar:recurrenceCalendar)!
precondition(recurrenceCalendar.component(.day,from:leapDue) == 29)
let pastDue = TaskCadence.nextMonth(from:januaryDue,after:leapDue,calendar:recurrenceCalendar)!
precondition(recurrenceCalendar.component(.month,from:pastDue) == 3 && recurrenceCalendar.component(.hour,from:pastDue) == 9)
let testSlot = DateInterval(start:januaryDue,duration:1800)
let adjacent = DateInterval(start:testSlot.end,duration:600)
precondition(!TaskCadence.overlaps(testSlot,busy:[adjacent],buffer:0))
precondition(TaskCadence.overlaps(testSlot,busy:[adjacent],buffer:5))
precondition(TaskCadence.overlaps(testSlot,busy:[testSlot],buffer:0))
print("Month boundaries, DST and travel gap checks passed")
