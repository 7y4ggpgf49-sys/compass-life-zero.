import Foundation

enum FocusClockError: LocalizedError {
    case running, duration, corrupt
    var errorDescription: String? {
        switch self {
        case .running: return "Stop or finish the current timer before starting another."
        case .duration: return "Choose 1 to 180 minutes per focus period."
        case .corrupt: return "Saved timer data could not be read."
        }
    }
}

struct FocusClockModel: Codable, Equatable {
    struct Session: Codable, Equatable {
        let id: UUID
        let minutes: Int
        let pomodoro: Bool
        var phase: Int
        var end: Date
        var pausedSeconds: TimeInterval?
        var last: Int { pomodoro ? 6 : 0 }
        var isBreak: Bool { phase % 2 == 1 }
        var duration: TimeInterval { Double(isBreak ? 5 : minutes) * 60 }
        var label: String {
            guard pomodoro else { return "Focus" }
            return isBreak ? "Break \(phase/2+1) of 3" : "Focus \(phase/2+1) of 4"
        }
        var completion: String {
            if phase == last { return pomodoro ? "Four focus rounds complete" : "Focus complete" }
            return isBreak ? "Break over. Start focus round \(phase/2+2)." : "Round \(phase/2+1) complete. Take five minutes."
        }
        func remaining(_ now: Date) -> TimeInterval {
            max(0, min(duration, pausedSeconds ?? end.timeIntervalSince(now)))
        }
        mutating func next() {
            phase += 1
            end = end.addingTimeInterval(duration)
        }
        var finish: Date {
            var copy = self
            while copy.phase < copy.last { copy.next() }
            return copy.end
        }
    }

    struct Result: Identifiable, Codable, Equatable {
        let id: String
        let date: Date
        let minutes: Int
        let pomodoro: Bool
    }
    struct Boundary: Equatable {
        let id: String
        let title: String
        let date: Date
    }

    private(set) var session: Session?
    private(set) var history = [Result]()
    var valid: Bool {
        guard let s = session else { return true }
        return (1...180).contains(s.minutes) && (0...s.last).contains(s.phase) &&
            (s.pausedSeconds.map { $0 > 0 && $0 <= s.duration } ?? true)
    }

    mutating func start(minutes:Int, pomodoro:Bool, now:Date) throws {
        guard (1...180).contains(minutes) else { throw FocusClockError.duration }
        advance(now)
        guard session == nil else { throw FocusClockError.running }
        session = Session(id:UUID(),minutes:minutes,pomodoro:pomodoro,phase:0,
                          end:now.addingTimeInterval(TimeInterval(minutes * 60)))
    }

    // Wall-clock boundaries remain fixed while the app is suspended.
    mutating func advance(_ now:Date) {
        guard var s = session, s.pausedSeconds == nil else { return }
        while s.end <= now {
            if !s.isBreak {
                history.append(Result(id:"\(s.id.uuidString).\(s.phase)",date:s.end,minutes:s.minutes,pomodoro:s.pomodoro))
                if history.count > 2000 { history.removeFirst(history.count-2000) }
            }
            guard s.phase < s.last else { session = nil; return }
            s.next()
        }
        session = s
    }

    mutating func togglePause(_ now:Date) {
        advance(now)
        guard var s = session else { return }
        if let remaining = s.pausedSeconds {
            s.end = now.addingTimeInterval(remaining)
            s.pausedSeconds = nil
        } else {
            s.pausedSeconds = s.remaining(now)
        }
        session = s
    }

    mutating func stop(_ now:Date) {
        advance(now)
        session = nil
    }
    mutating func clearHistory() { history = [] }

    func boundaries(after now:Date) -> [Boundary] {
        guard var s = session, s.pausedSeconds == nil else { return [] }
        var result = [Boundary]()
        while true {
            if s.end > now { result.append(Boundary(id:"focus.\(s.id.uuidString).\(s.phase)",title:s.completion,date:s.end)) }
            guard s.phase < s.last else { break }
            s.next()
        }
        return result
    }

    func totals(on date:Date, calendar:Calendar = .current) -> (minutes:Int,rounds:Int) {
        let matching = history.filter { calendar.isDate($0.date,inSameDayAs:date) }
        return (matching.reduce(0) { $0 + $1.minutes },matching.count)
    }
}
