import Foundation
@main enum WristDeliveryTest {
    static func main() throws {
        let now = Date(timeIntervalSince1970:1_600_000_000)
        let key = UUID()
        var inbox = WristDelivery()
        inbox.resolve(key,sent:now,now:now)
        let restored = try JSONDecoder().decode(WristDelivery.self,from:JSONEncoder().encode(inbox))
        precondition(restored.resolved[key] == now)
        precondition(WristDelivery.valid(kind:"Water (oz)",amount:8,sent:now,text:"Watch",now:now))
        precondition(!WristDelivery.valid(kind:"Water (oz)",amount:129,sent:now,text:"",now:now))
        precondition(!WristDelivery.valid(kind:"Friday",amount:1,sent:.distantPast,text:"hello",now:now))
        precondition(!WristDelivery.valid(kind:"Unknown",amount:1,sent:now,text:"",now:now))
        precondition(!WristDelivery.valid(kind:"Friday",amount:1,sent:now,text:"",now:now))
        precondition(WristDelivery.overlap(start:now,duration:30,manualEnd:now.addingTimeInterval(1800),manualMinutes:30))
        precondition(!WristDelivery.overlap(start:now,duration:30,manualEnd:now.addingTimeInterval(3600),manualMinutes:30))
        inbox.resolve(UUID(),sent:now,now:now.addingTimeInterval(8*86400))
        precondition(inbox.resolved[key] == nil)
        let snapshot = WristWorkoutSnapshot(start:now,minutes:35,note:"Apple Watch")
        let entry = try JSONDecoder().decode(WristWorkoutSnapshot.self,from:JSONEncoder().encode(snapshot))
        precondition(entry.matches(start:now,minutes:35,note:"Apple Watch"))
        precondition(!entry.matches(start:now,minutes:34,note:"Apple Watch"))
        precondition(!entry.matches(start:now,minutes:35,note:"Changed"))
        precondition(!entry.matches(start:now.addingTimeInterval(5),minutes:35,note:"Apple Watch"))
        print("PASS • Watch request receipts, invalid payloads, workout overlap and expiry")
    }
}
