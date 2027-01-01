import Foundation

@main enum FocusClockTest {
    static func main() throws {
        let start = Date(timeIntervalSince1970:1_700_000_000)
        func time(_ seconds:Double) -> Date { start.addingTimeInterval(seconds) }
        var timer = FocusClockModel()
        for invalid in [0,-1,181] {
            do { try timer.start(minutes:invalid,pomodoro:false,now:start); preconditionFailure() }
            catch FocusClockError.duration {}
        }
        try timer.start(minutes:25,pomodoro:true,now:start)
        let phases = timer.boundaries(after:start)
        precondition(phases.count == 7 && Set(phases.map(\.id)).count == 7)
        precondition(phases.map(\.date) == [1500,1800,3300,3600,5100,5400,6900].map { time(Double($0)) })
        precondition(timer.session?.finish == phases.last?.date)
        do { try timer.start(minutes:1,pomodoro:false,now:start); preconditionFailure() }
        catch FocusClockError.running {}
        timer.togglePause(time(1499))
        precondition(timer.session?.pausedSeconds == 1 && timer.boundaries(after:start).isEmpty)
        let saved = try JSONEncoder().encode(timer)
        timer = try JSONDecoder().decode(FocusClockModel.self,from:saved)
        timer.advance(time(9200))
        precondition(timer.history.isEmpty && timer.valid)
        timer.togglePause(time(9200))
        timer.advance(time(9201))
        precondition(timer.session?.isBreak == true && timer.history.count == 1)
        precondition(timer.boundaries(after:time(9201)).first?.date == time(9501))
        timer.advance(time(20000))
        timer.advance(time(20000))
        precondition(timer.history.count == 4 && timer.session == nil)
        precondition(timer.history.reduce(0) { $0 + $1.minutes } == 100)
        timer.clearHistory()
        try timer.start(minutes:10,pomodoro:false,now:start)
        timer.stop(time(599))
        precondition(timer.history.isEmpty)
        try timer.start(minutes:1,pomodoro:false,now:start)
        timer.advance(time(60))
        precondition(timer.totals(on:time(60)).minutes == 1 && timer.boundaries(after:start).isEmpty)
        print("Focus clock scheduling, recovery, pause, history and validation passed")
    }
}
