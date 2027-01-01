import Foundation

/// Read-only projection. No titles or free text from imports become commands.
enum LifePulse {
    struct Item {
        let id: UUID
        let title: String
        let due: Date
        let priority: Int
        let done: Bool
        let requires: [UUID]
        let goal: UUID?
    }
    struct Focus {
        var next: Item?
        var blocked = 0
        var overdue = 0
        var unlocked = 0
        var invalid = 0
        var goalProgress: (done:Int,total:Int)?
        var summary: String {
            var lines = [String]()
            if let next {
                lines.append("Start with " + next.title + ".")
                if unlocked > 0 { lines.append("This would unblock \(unlocked) dependent task\(unlocked == 1 ? "" : "s").") }
                if let goalProgress { lines.append("\(goalProgress.done) of \(goalProgress.total) linked tasks complete.") }
            } else if blocked > 0 { lines.append("Review dependencies before scheduling more work.") }
            else if invalid == 0 { lines.append("No open tasks.") }
            if overdue > 0 { lines.append("\(overdue) overdue.") }
            if invalid > 0 { lines.append("Review \(invalid) ambiguous or missing task links.") }
            return lines.joined(separator:" ")
        }
    }

    /// Propagate urgency upstream. Count only direct releases, never assume that
    /// resolving one prerequisite completes the rest of a chain.
    static func focus(_ items:[Item],now:Date) -> Focus {
        let groups = Dictionary(grouping:items,by:\.id)
        let unique = groups.compactMapValues { $0.count == 1 ? $0.first : nil }
        var result = Focus()
        result.invalid = groups.count - unique.count
        var unlocks = [UUID:Int]()
        var ready = [Item]()
        var urgency = [UUID:Date]()
        for item in unique.values where !item.done {
            if item.due < now { result.overdue += 1 }
            let open = Set(item.requires.filter { unique[$0]?.done != true })
            if open.isEmpty { ready.append(item); continue }
            result.blocked += 1
            guard !open.contains(item.id),open.allSatisfy({ unique[$0] != nil }) else {
                result.invalid += 1
                continue
            }
            if open.count == 1,let id = open.first { unlocks[id,default:0] += 1 }
        }
        // Process earliest deadlines first. Visit each node once, even with cycles.
        for item in unique.values.sorted(by: { $0.due < $1.due }) where !item.done {
            var stack = [item.id]
            while let id = stack.popLast() {
                guard urgency[id] == nil,let current = unique[id],!current.done else { continue }
                urgency[id] = item.due
                stack.append(contentsOf:current.requires)
            }
        }
        result.next = ready.min { a,b in
            let left = min(a.due,urgency[a.id] ?? a.due)
            let right = min(b.due,urgency[b.id] ?? b.due)
            if (left <= now) != (right <= now) { return left <= now }
            if a.priority != b.priority { return a.priority > b.priority }
            if left != right { return left < right }
            return a.id.uuidString < b.id.uuidString
        }
        if let next = result.next {
            result.unlocked = unlocks[next.id,default:0]
            if let goal = next.goal {
                let linked = unique.values.filter { $0.goal == goal }
                result.goalProgress = (linked.filter(\.done).count,linked.count)
            }
        }
        return result
    }

    enum Measure:String,CaseIterable,Identifiable {
        case income = "Income", expense = "Expense", sleep = "Sleep (min)", protein = "Protein (g)"
        case water = "Water (oz)", calories = "Calories", training = "Training (min)"
        case work = "Work (min)", learning = "Learning (min)"
        var id:String { rawValue }
        var money:Bool { self == .income || self == .expense }
        var health:Bool { targetKey != nil }
        var targetKey:String? {
            switch self {
            case .sleep: return "daily.sleep"
            case .protein: return "daily.protein"
            case .water: return "daily.water"
            case .calories: return "daily.energy"
            case .training: return "daily.training"
            default: return nil
            }
        }
        func format(_ value:Double) -> String {
            money ? (value/100).formatted(.currency(code:"USD")) : value.formatted(.number.precision(.fractionLength(0...1)))
        }
    }
    struct Sample {
        let kind:Measure
        let date:Date
        let value:Int
    }
    struct Trend:Identifiable {
        let kind:Measure
        let current:Double?
        let prior:Double?
        let recordedDays:Int
        let reached:Int?
        let daily:[Date:Double]
        var id:Measure { kind }
        var description:String {
            var text = kind.rawValue + " · " + (current.map(kind.format) ?? "No entries")
            if let prior { text += " vs " + kind.format(prior) + " previously" }
            if let reached { text += ". Reached the current target on \(reached) of \(recordedDays) recorded days." }
            return text
        }
    }
    /// Compare complete local days. Missing days are unknown, including days
    /// with no ledger entries. Health averages use recorded days only.
    static func trends(_ samples:[Sample],days:Int,now:Date,calendar:Calendar,targets:[Measure:Int]) -> [Trend] {
        let end = calendar.startOfDay(for:now)
        guard (1...31).contains(days),let start = calendar.date(byAdding:.day,value:-days,to:end),
              let previous = calendar.date(byAdding:.day,value:-days,to:start) else { return [] }
        var buckets = [Measure:[Date:Double]]()
        for row in samples where row.date >= previous && row.date < end && (0...1_000_000_000).contains(row.value) {
            buckets[row.kind,default:[:]][calendar.startOfDay(for:row.date),default:0] += Double(row.value)
        }
        return Measure.allCases.compactMap { kind -> Trend? in
            guard let series = buckets[kind] else { return nil }
            let recent = series.filter { $0.key >= start }
            let older = series.filter { $0.key < start }
            func value(_ map:[Date:Double]) -> Double? {
                guard !map.isEmpty else { return nil }
                return map.values.reduce(0,+) / (kind.health ? Double(map.count) : 1)
            }
            let target = targets[kind] ?? 0
            let reached = target > 0 && !recent.isEmpty ? recent.values.filter { $0 >= Double(target) }.count : nil
            return Trend(kind:kind,current:value(recent),prior:value(older),recordedDays:recent.count,reached:reached,daily:recent)
        }
    }
}
