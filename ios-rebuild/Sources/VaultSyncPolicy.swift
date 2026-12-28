import Foundation

enum VaultSyncPolicy {
    static let intervals = [0, 2, 5, 15, 30]

    static func due(minutes: Int, lastSync: Date?, lastAttempt: Date?, now: Date) -> Bool {
        guard minutes > 0, intervals.contains(minutes) else { return false }
        return [lastSync, lastAttempt].compactMap { $0 }.allSatisfy {
            now.timeIntervalSince($0) >= TimeInterval(minutes) * 60
        }
    }

    static func validCode(_ code: String) -> Bool {
        (6...10).contains(code.utf8.count) && code.utf8.allSatisfy { (48...57).contains($0) }
    }
}
