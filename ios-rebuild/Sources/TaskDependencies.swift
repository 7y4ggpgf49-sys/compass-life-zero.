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
