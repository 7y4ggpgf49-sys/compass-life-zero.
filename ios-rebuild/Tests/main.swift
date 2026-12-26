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
print("Passed 16 command and 2 day-boundary checks")
