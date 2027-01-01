import SwiftData
import Foundation

// Capture values before deletion. Never read properties of a deleted SwiftData model.
struct TaskRemoval {
    let id:UUID
    let title:String
    let due,created:Date
    let complete:Bool
    let goal,next:UUID?
    let requirements:[UUID]
    let priority,repeatDays:Int
    let hadPlan:Bool

    @MainActor static func delete(_ id:UUID,in container:ModelContainer) throws -> Self {
        let db = ModelContext(container)
        let tasks = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { $0.id == id }))
        let plans = try db.fetch(FetchDescriptor<TaskPlan>())
        let owned = plans.filter { $0.taskID == id }
        guard tasks.count == 1,let task = tasks.first,owned.count <= 1 else {
            throw TaskProgress.Problem("Task changed or has duplicate records. Refresh and check Storage integrity.")
        }
        guard !plans.contains(where:{ $0.requirements.contains(id) }) else {
            throw TaskProgress.Problem("Remove this prerequisite from dependent tasks before deleting it.")
        }
        let plan = owned.first
        let undo = Self(id:id,title:task.title,due:task.dueDate,created:task.createdAt,complete:task.isComplete,
                        goal:plan?.goalID,next:plan?.nextID,requirements:plan?.requirements ?? [],
                        priority:plan?.priority ?? 1,repeatDays:plan?.repeatDays ?? 0,hadPlan:plan != nil)
        if let plan { db.delete(plan) }
        db.delete(task)
        try db.save()
        return undo
    }

    @MainActor func restore(in container:ModelContainer) throws {
        let db = ModelContext(container)
        let tasks = try db.fetch(FetchDescriptor<CompassTask>())
        let plans = try db.fetch(FetchDescriptor<TaskPlan>())
        guard !tasks.contains(where:{ $0.id == id }), !plans.contains(where:{ $0.taskID == id }) else {
            throw TaskProgress.Problem("A task or plan with that ID already exists.")
        }
        let task = CompassTask(id:id,title:title,dueDate:due,isComplete:complete,createdAt:created)
        try TaskProgress.validate(task,after:requirements,plans:plans,tasks:tasks,requireComplete:false)
        db.insert(task)
        if hadPlan {
            let plan = TaskPlan(taskID:id,goal:goal,priority:priority,repeatDays:repeatDays)
            plan.nextID = next
            plan.prerequisiteID = requirements.first
            plan.additionalPrerequisites = Array(requirements.dropFirst())
            db.insert(plan)
        }
        try db.save()
    }
}
