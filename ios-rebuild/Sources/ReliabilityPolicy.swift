import Foundation

enum ReliabilityPolicy {
    static func duplicates<T:Hashable>(_ ids:[T]) -> Int { ids.count - Set(ids).count }

    // Half-open intervals allow touching appointments. Slide to the next
    // quarter-hour after a collision instead of probing every minute.
    static func openings(after:Date, duration:TimeInterval, busy:[DateInterval], calendar:Calendar = .current) -> [Date] {
        guard duration > 0, duration <= 12*3600 else { return [] }
        let spans = busy.sorted { $0.start < $1.start }
        var results = [Date]()
        var index = 0
        for offset in 0..<14 {
            guard let day = calendar.date(byAdding:.day,value:offset,to:after),
                  let start = calendar.date(bySettingHour:8,minute:0,second:0,of:day),
                  let end = calendar.date(bySettingHour:20,minute:0,second:0,of:day) else { continue }
            var cursor = start
            var daily = 0
            while daily < 2 && cursor.addingTimeInterval(duration) <= end {
                if cursor < after { cursor = cursor.addingTimeInterval(900); continue }
                while index < spans.count && spans[index].end <= cursor { index += 1 }
                let finish = cursor.addingTimeInterval(duration)
                if index < spans.count && spans[index].start < finish {
                    cursor = start.addingTimeInterval(ceil(spans[index].end.timeIntervalSince(start)/900)*900)
                } else {
                    results.append(cursor)
                    if results.count == 6 { return results }
                    daily += 1
                    cursor = cursor.addingTimeInterval(ceil(duration/900)*900)
                }
            }
        }
        return results
    }

    static func maySend(enabled:Bool, active:Bool, interval:Int, syncing:Bool, queued:Bool, conflict:Bool, previous:Date?, now:Date) -> Bool {
        guard enabled && active && interval > 0 && !syncing && !queued && !conflict else { return false }
        return previous.map { now.timeIntervalSince($0) >= 60 } ?? true
    }
}

extension ReliabilityPolicy {
    // Linear-time cycle audit. Count nodes that cannot be resolved, including
    // any steps that depend on a cycle. Missing links are reported separately.
    static func blocked(_ links:[UUID:[UUID]]) -> Int {
        var counts = [UUID:Int]()
        var children = [UUID:[UUID]]()
        for (id,parents) in links {
            let known = Set(parents).filter { links[$0] != nil }
            counts[id] = known.count
            for parent in known { children[parent,default:[]].append(id) }
        }
        var ready = counts.compactMap { $0.value == 0 ? $0.key : nil }
        var resolved = 0
        while let id = ready.popLast() {
            resolved += 1
            for child in children[id] ?? [] {
                counts[child,default:0] -= 1
                if counts[child] == 0 { ready.append(child) }
            }
        }
        return links.count - resolved
    }
}
