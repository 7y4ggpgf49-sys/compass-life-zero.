import Foundation

@main enum ReliabilityPolicyTest {
    static func main() {
        var cal = Calendar(identifier:.gregorian)
        cal.timeZone = TimeZone(secondsFromGMT:0)!
        let now = cal.date(from:DateComponents(year:2028,month:2,day:29,hour:8))!
        let busy = [DateInterval(start:now.addingTimeInterval(3600),duration:3599), DateInterval(start:now,duration:1800)]
        let slots = ReliabilityPolicy.openings(after:now,duration:1800,busy:busy,calendar:cal)
        precondition(slots.count == 6 && slots[0] == now.addingTimeInterval(1800) && slots[1] == now.addingTimeInterval(7200))
        precondition(ReliabilityPolicy.openings(after:now,duration:0,busy:[]).isEmpty)
        precondition(ReliabilityPolicy.duplicates(["a","b","a"]) == 1)
        func send(_ flags:[Bool], prior:Date? = nil) -> Bool {
            ReliabilityPolicy.maySend(enabled:flags[0],active:flags[1],interval:flags[2] ? 5 : 0,syncing:flags[3],
                                      queued:flags[4],conflict:flags[5],previous:prior,now:now)
        }
        let a = UUID(), b = UUID(), c = UUID()
        precondition(ReliabilityPolicy.blocked([a:[b],b:[c],c:[]]) == 0)
        precondition(ReliabilityPolicy.blocked([a:[b],b:[c],c:[b]]) == 3)
        let ready = [true,true,true,false,false,false]
        precondition(send(ready) && !send(ready,prior:now))
        for i in ready.indices {
            var disabled = ready
            disabled[i].toggle()
            precondition(!send(disabled))
        }
    }
}
