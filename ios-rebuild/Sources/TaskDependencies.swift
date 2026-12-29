import Foundation

enum TaskDependencies {
    struct Cycle: LocalizedError {
        var errorDescription: String? { "These prerequisites form a cycle. Change the links before saving." }
    }

    // An iterative depth-first walk permits shared ancestors but rejects active-path cycles.
    static func ancestors(of root: UUID, links: [UUID:[UUID]]) throws -> Set<UUID> {
        var stack = [(root,false)]
        var active = Set<UUID>()
        var finished = Set<UUID>()
        while let (id,leaving) = stack.popLast() {
            if leaving {
                active.remove(id)
                finished.insert(id)
            } else if !finished.contains(id) {
                guard active.insert(id).inserted else { throw Cycle() }
                stack.append((id,true))
                for child in links[id] ?? [] { stack.append((child,false)) }
            }
        }
        finished.remove(root)
        return finished
    }
}

enum TaskCadence {
    // Positive intervals remain elapsed calendar days in all existing archives.
    static let monthly = -1
    static func nextMonth(from prior:Date,after now:Date,calendar:Calendar = .current) -> Date? {
        let delta = calendar.dateComponents([.month],from:prior,to:now).month ?? 0
        let step = max(1,delta)
        guard let next = calendar.date(byAdding:.month,value:step,to:prior) else { return nil }
        return next > now ? next : calendar.date(byAdding:.month,value:step+1,to:prior)
    }
}

extension TaskCadence {
    static func overlaps(_ slot:DateInterval,busy:[DateInterval],buffer:Int) -> Bool {
        let pad = Double(max(0,buffer))*60
        return busy.contains { slot.start < $0.end.addingTimeInterval(pad) && slot.end > $0.start.addingTimeInterval(-pad) }
    }
}
