import Foundation

@main enum Project365Test {
    static func main() throws {
        var cal = Calendar(identifier:.gregorian)
        cal.timeZone = TimeZone(identifier:"America/New_York")!
        let start = cal.date(from:DateComponents(year:2024,month:1,day:1))!
        for goal in Project365Plan.Goal.allCases {
            for count in 3...5 {
                let days = (0..<365).map { Project365Plan.plan($0,start:start,goal:goal,days:count,easy:false,calendar:cal) }
                precondition(days.allSatisfy(\.safeToResume))
                var broken = days.first(where:{ !$0.moves.isEmpty })!
                broken.moves[0].completed = 21
                precondition(!broken.safeToResume)
                broken.moves[0].completed = 0
                broken.moves.append(broken.moves[0])
                precondition(!broken.safeToResume)
                precondition(days.filter { !$0.rest }.count == count*52)
                precondition(Set(days.map(\.date)).count == 365 && days.last?.rest == true)
                precondition(days[21].phase == "Recovery week")
                precondition(days[59].date == cal.date(from:DateComponents(year:2024,month:2,day:29)))
                precondition(days.allSatisfy { $0.rest ? $0.moves.isEmpty : $0.target > 0 && $0.minutes > 0 })
            }
        }
        var workout = Project365Plan.plan(0,start:start,goal:.strength,days:4,easy:true)
        workout.moves[1].completed = 1
        workout.moves[1].load = 10
        precondition(workout.volume == 60)
        workout.toggleTimer(start)
        workout.toggleTimer(start.addingTimeInterval(100))
        let restored = try JSONDecoder().decode(Project365Plan.Day.self,from:JSONEncoder().encode(workout))
        precondition(restored == workout && restored.elapsed(start.addingTimeInterval(200)) == 100)
        let streak = Project365Plan.streak(days:[0,1,2,4,5],through:6)
        precondition(streak.current == 2 && streak.best == 3)
        print("Project 365 plans, calendar boundaries, workout recovery and streaks passed")
    }
}
