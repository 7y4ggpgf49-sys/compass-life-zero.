import Foundation
struct RetryPlan:Codable,Equatable {
    var failures = 0
    var next = Date.distantPast
    mutating func failed(_ now:Date) {
        failures = min(11,max(0,failures)) + 1
        let minutes = min(60,1 << min(6,failures-1))
        next = now.addingTimeInterval(Double(minutes*60))
    }
    var needsReview:Bool { failures >= 12 || failures < 0 || !next.timeIntervalSinceReferenceDate.isFinite }
    func ready(_ now:Date) -> Bool { !needsReview && (now >= next || next.timeIntervalSince(now) > 3600) }
}
