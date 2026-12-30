import Foundation

struct PlanningOptions: Codable, Equatable {
    struct Reservation: Identifiable, Codable, Equatable {
        var id = UUID()
        var weekday: Int
        var start: Int
        var end: Int
    }

    var start = 480
    var end = 1260
    var duration = 30
    var buffer = 0
    var overrides: [UUID: Int] = [:]
    var reserved: [Reservation] = []

    static let key = "compass.planning.options.v1"
    // Previous builds omit this optional receipt. Only the most recent
    // approved import can be undone, and only while its rows still match.
    var setupReceipt:[Reservation]?
    enum Failure:LocalizedError {
        case damaged, stale, overlap
        var errorDescription:String? {
            switch self {
            case .damaged:return "Planner settings could not be validated. Your stored copy was preserved. Check your backup before editing."
            case .stale:return "Availability changed. Return to the planner and review the latest schedule."
            case .overlap:return "An unavailable block overlaps another. Review the schedule before importing."
            }
        }
    }
    private func validate() throws {
        guard (0...1439).contains(start),(0...1440).contains(end),
              (0...60).contains(buffer),(5...480).contains(duration),
              overrides.values.allSatisfy({(5...480).contains($0)}),
              Set(reserved.map(\.id)).count == reserved.count,
              reserved.allSatisfy({(1...7).contains($0.weekday) && $0.start >= 0 && $0.end <= 1440 && $0.start < $0.end})
        else { throw Failure.damaged }
    }
    static func read(_ prefs:UserDefaults = .standard) throws -> Self {
        guard prefs.object(forKey:key) != nil else { return Self() }
        guard let data = prefs.data(forKey:key),let saved = try? JSONDecoder().decode(Self.self,from:data)
        else { throw Failure.damaged }
        try saved.validate()
        return saved
    }
    @MainActor func write(replacing expected:Self,to prefs:UserDefaults = .standard) throws {
        try validate()
        guard try Self.read(prefs) == expected else { throw Failure.stale }
        prefs.set(try JSONEncoder().encode(self),forKey:Self.key)
        guard try Self.read(prefs) == self else { throw Failure.stale }
    }
    mutating func add(_ blocks:[LifeBlock]) throws -> Int {
        var proposed = self
        var added = [Reservation]()
        for block in blocks {
            let existing = proposed.reserved.map { LifeBlock(day:$0.weekday,start:$0.start,end:$0.end) }
            if existing.contains(block) { continue }
            guard !existing.contains(where:block.overlaps) else { throw Failure.overlap }
            let row = Reservation(weekday:block.day,start:block.start,end:block.end)
            proposed.reserved.append(row)
            added.append(row)
        }
        try proposed.validate()
        if !added.isEmpty { proposed.setupReceipt = added; self = proposed }
        return added.count
    }
    mutating func undoImport() throws {
        guard let receipt = setupReceipt,!receipt.isEmpty, receipt.allSatisfy({reserved.contains($0)}) else { throw Failure.stale }
        let ids = Set(receipt.map(\.id))
        reserved.removeAll { ids.contains($0.id) }
        setupReceipt = nil
    }
    func unavailable(_ day:Date,cal:Calendar = .current) -> [DateInterval] {
        let startOfDay = cal.startOfDay(for:day)
        guard let tomorrow = cal.date(byAdding:.day,value:1,to:startOfDay) else { return [] }
        func at(_ minute:Int) -> Date {
            if minute == 1440 { return tomorrow }
            return cal.date(bySettingHour:minute/60,minute:minute%60,second:0,of:day) ?? startOfDay
        }
        var spans = reserved.filter { $0.weekday == cal.component(.weekday,from:day) }.map { ($0.start,$0.end) }
        spans += [(0,start),(end,1440)]
        return spans.compactMap { pair in
            let a = at(pair.0), b = at(pair.1)
            return b > a ? DateInterval(start:a,end:b) : nil
        }
    }
}
