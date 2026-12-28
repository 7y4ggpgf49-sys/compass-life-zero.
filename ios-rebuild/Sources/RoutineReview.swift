import SwiftData
import SwiftUI

struct RoutineReview: View {
    @Bindable var routine: CompassRoutine
    @Environment(\.modelContext) private var db
    @Query private var tasks: [CompassTask]
    @State private var confirm = false
    @State private var repair = false
    @State private var status = ""
    private var dates: [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for:.now)
        let start = calendar.startOfDay(for:routine.next)
        guard routine.interval > 0 else { return [routine.next] }
        return (0..<14).compactMap { offset in
            guard let day = calendar.date(byAdding:.day,value:offset,to:today),
                  let distance = calendar.dateComponents([.day],from:start,to:day).day,
                  distance >= 0, distance % routine.interval == 0 else { return nil }
            return calendar.date(byAdding:.day,value:distance,to:routine.next)
        }
    }
    private var missing: [Int] {
        guard let policy = try? RoutinePolicy.read(routine.policyData) else { return [] }
        return policy.previous.indices.filter { i in
            routine.steps.indices.contains(i) && !tasks.contains { $0.id == policy.previous[i] }
        }
    }
    var body: some View {
        Form {
            Section("Next 14 days • nominal schedule") {
                Text("Paused routines and unmet conditions do not create tasks. Missed dates combine into one run.")
                ForEach(dates,id:\.self) { day in Text(day.formatted()) }
                Toggle("Automatic runs while active",isOn:Binding(get:{routine.manualOnly != true},set:{routine.manualOnly = !$0; save()}))
                Text("First due • " + routine.next.formatted())
                Text(routine.steps.joined(separator:" → "))
                Button("Review and run due steps") { confirm = true }
                    .disabled(routine.paused)
            }
            Section("Previous run") {
                if missing.isEmpty { Text("No missing task links detected.") }
                else {
                    ForEach(missing,id:\.self) { index in Text(routine.steps[index]) }
                    Button("Repair missing tasks") { repair = true }
                }
            }
            Text(status)
        }.navigationTitle(routine.title)
        .confirmationDialog("Create the displayed steps if due and all conditions pass?",isPresented:$confirm,titleVisibility:.visible) {
            Button("Run now") {
                do {
                    let now = Date()
                    try CompassRoutine.process(db.container,now:now,approved:routine.id)
                    let id = routine.id
                    let check = ModelContext(db.container)
                    let result = try check.fetch(FetchDescriptor<CompassRoutine>(predicate:#Predicate { $0.id == id }))
                    status = result.first?.history.last == now ? "Created linked tasks." : "Not due or conditions are waiting."
                } catch { status = error.localizedDescription }
            }
        }
        .confirmationDialog("Recreate the listed tasks, including any deliberately deleted ones?",isPresented:$repair,titleVisibility:.visible) {
            Button("Restore missing steps") { restore() }
        }
    }
    private func save() {
        do { try db.save(); status = "Saved." }
        catch { db.rollback(); status = error.localizedDescription }
    }
    private func restore() {
        do {
            let policy = try RoutinePolicy.read(routine.policyData)
            let plans = try db.fetch(FetchDescriptor<TaskPlan>())
            for i in missing {
                let id = policy.previous[i]
                db.insert(CompassTask(id:id,title:routine.steps[i],dueDate:Date.now.addingTimeInterval(Double((i+1)*policy.spacing)*60)))
                if !plans.contains(where:{ $0.taskID == id }) {
                    let plan = TaskPlan(taskID:id,goal:policy.goal,priority:policy.highPriority ? 2 : 1)
                    if i > 0 { plan.prerequisiteID = policy.previous[i-1] }
                    db.insert(plan)
                }
            }
            save()
        } catch { db.rollback(); status = error.localizedDescription }
    }
}
