import Foundation

/// Acknowledgement means that the phone retained the request for review.
/// User approval is separate. A repeated packet cannot re-open a decision.
struct WristDelivery:Codable,Equatable {
    private(set) var resolved = [UUID:Date]()
    static let horizon:TimeInterval = 7*86400
    static func valid(kind:String,amount:Int,sent:Date,text:String,now:Date) -> Bool {
        guard sent.timeIntervalSince1970.isFinite, sent <= now.addingTimeInterval(300),
              sent > now.addingTimeInterval(-horizon),text.utf8.count <= 2000 else { return false }
        switch kind {
        case "Training (min)": return (1...720).contains(amount)
        case "Water (oz)": return (1...128).contains(amount)
        case "Friday": return amount == 1 && !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
        default: return false
        }
    }
    mutating func resolve(_ id:UUID,sent:Date,now:Date) {
        let cutoff = now.addingTimeInterval(-Self.horizon-300)
        resolved = resolved.filter { $0.value > cutoff }
        resolved[id] = sent
    }
    static func overlap(start:Date,duration:Int,manualEnd:Date,manualMinutes:Int) -> Bool {
        duration == manualMinutes && abs(start.addingTimeInterval(Double(duration)*60).timeIntervalSince(manualEnd)) < 600
    }
}

struct WristWorkoutSnapshot:Codable,Equatable {
    let start:Date
    let minutes:Int
    let note:String
    func matches(start:Date,minutes:Int,note:String) -> Bool {
        abs(self.start.timeIntervalSince(start)) < 0.001 && self.minutes == minutes && self.note == note
    }
}
