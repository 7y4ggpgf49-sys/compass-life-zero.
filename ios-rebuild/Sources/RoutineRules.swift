import SwiftData
import SwiftUI
import EventKit

@MainActor enum RoutineCheck {
    static func waiting(_ routine: CompassRoutine, policy: RoutinePolicy, db: ModelContext,
                        now: Date, completed: Set<UUID>) throws -> String? {
        var prior: Date?
        if let id = policy.after {
            let all = try db.fetch(FetchDescriptor<CompassRoutine>())
            guard let prerequisite = all.first(where: { $0.id == id }) else { return "Prerequisite routine missing." }
            prior = prerequisite.history.last
        }
        if let reason = policy.waiting(now:now,last:routine.history.last,priorRun:prior,completed:completed) { return reason }
        if let goal = policy.goal {
            let goals = try db.fetch(FetchDescriptor<CompassGoal>())
            if !goals.contains(where: { $0.id == goal && !$0.isComplete }) { return "Linked goal is missing or complete." }
        }
        if let habit = policy.habit {
            let habits = try db.fetch(FetchDescriptor<DailyHabit>())
            let key = DailyHabit.key(now)
            if !habits.contains(where: { $0.id == habit && $0.days.contains(key) }) { return "Waiting for today’s habit check-in." }
        }
        let start = Calendar.current.startOfDay(for:now)
        if let days = policy.billWindow {
            let bills = try db.fetch(FetchDescriptor<CompassBill>())
            guard let end = Calendar.current.date(byAdding:.day,value:days+1,to:start),
                  bills.contains(where: { !$0.paid && $0.due < end }) else { return "No outstanding bill in this window." }
        }
        if !policy.eventName.isEmpty {
            guard EKEventStore.authorizationStatus(for:.event) == .fullAccess else { return "Allow full Calendar access in Calendar first." }
            let store = EKEventStore()
            guard now > start else { return "Waiting for a matching meeting to end today." }
            let predicate = store.predicateForEvents(withStart:start,end:now,calendars:nil)
            let found = store.events(matching:predicate).contains { event in
                !event.isAllDay && event.status != .canceled && event.endDate <= now &&
                event.endDate >= start && (event.title ?? "").localizedCaseInsensitiveContains(policy.eventName)
            }
            if !found { return "Waiting for a matching meeting to end today." }
        }
        return nil
    }
}

struct RoutineRules: View {
    let routine: CompassRoutine
    @Environment(\.modelContext) private var db
    @Environment(\.dismiss) private var dismiss
    @Query(sort:\CompassRoutine.title) private var routines:[CompassRoutine]
    @Query(sort:\DailyHabit.title) private var habits:[DailyHabit]
    @Query(sort:\CompassGoal.title) private var goals:[CompassGoal]
    @State private var policy = RoutinePolicy()
    @State private var message = ""
    @State private var loaded = false
    @State private var confirm = false

    var body: some View {
        Form {
            if !message.isEmpty { Text(message) }
            if loaded {
                schedule
                conditions
                Section("Generated tasks") {
                    Stepper("Minutes per step • \(policy.spacing)",value:$policy.spacing,in:5...180,step:5)
                    Toggle("High priority",isOn:$policy.highPriority)
                    Picker("Linked goal",selection:$policy.goal) {
                        Text("None").tag(nil as UUID?)
                        ForEach(goals) { goal in Text(goal.title).tag(Optional(goal.id)) }
                    }
                    Text("A missing or completed goal blocks new runs. Choose None to unlink it.").font(.caption)
                }
                Button("Check conditions without running") { check() }
                Button("Save rules") { confirm = true }.disabled(policy.allowedDays.isEmpty || policy.eventName.count > 100)
            }
        }.navigationTitle("Run rules")
        .onAppear {
            guard !loaded else { return }
            do { policy = try RoutinePolicy.read(routine.policyData); loaded = true }
            catch { message = "These rules could not be read. Keep this routine paused." }
        }
        .confirmationDialog("Save these rules? A due routine can run on the next foreground check.",isPresented:$confirm,titleVisibility:.visible) {
            Button("Save rules") { save() }
        }
    }

    private var schedule: some View {
        Section("Allowed weekdays") {
            ForEach(1...7,id:\.self) { day in
                Toggle(Calendar.current.weekdaySymbols[day-1],isOn:Binding(
                    get:{policy.allowedDays.contains(day)},
                    set:{ on in
                        if on { policy.allowedDays.insert(day) } else { policy.allowedDays.remove(day) }
                    }))
            }
            Text("A due run waits for the next allowed day while Compass is open. Missed runs combine.").font(.caption)
        }
    }

    private var conditions: some View {
        Section("Require all selected conditions") {
            Picker("After routine",selection:$policy.after) {
                Text("None").tag(nil as UUID?)
                ForEach(routines.filter { $0.id != routine.id }) { item in Text(item.title).tag(Optional(item.id)) }
            }
            Text("The other routine must have run since this one last ran.").font(.caption)
            Toggle("Finish previous steps first",isOn:$policy.waitForPrevious)
            Picker("Habit checked today",selection:$policy.habit) {
                Text("None").tag(nil as UUID?)
                ForEach(habits) { item in Text(item.title).tag(Optional(item.id)) }
            }
            Picker("Outstanding bill",selection:$policy.billWindow) {
                Text("None").tag(nil as Int?)
                Text("Overdue or today").tag(Optional(0))
                Text("Through tomorrow").tag(Optional(1))
                Text("Through seven days").tag(Optional(7))
            }
            TextField("Meeting ended today • title contains",text:$policy.eventName)
            Text("Optional, up to 100 characters. Uses timed Apple Calendar events on this device. Leave blank to ignore meetings.").font(.caption)
        }
    }

    private func check() {
        do {
            let finished = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { $0.isComplete }))
            let ids = Set(finished.map(\.id))
            let now = Date()
            let start = Calendar.current.startOfDay(for:now)
            let rows = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.created >= start && $0.created <= now }))
            guard routine.canRun(completed:ids,categories:Set(rows.map(\.category))) else {
                message = "Waiting for a required task or log entry."; return
            }
            message = try RoutineCheck.waiting(routine,policy:policy,db:db,now:now,completed:ids)
                ?? "Conditions met. Schedule and pause settings still apply."
        } catch { message = error.localizedDescription }
    }

    private func save() {
        do {
            var links = [UUID:[UUID]]()
            for item in routines where item.id != routine.id {
                if let parent = try RoutinePolicy.read(item.policyData).after { links[item.id] = [parent] }
            }
            if let id = policy.after { links[routine.id] = [id] }
            _ = try TaskDependencies.ancestors(of:routine.id,links:links)
            var updated = policy
            updated.previous = try RoutinePolicy.read(routine.policyData).previous
            updated.eventName = updated.eventName.trimmingCharacters(in:.whitespacesAndNewlines)
            routine.policyData = try JSONEncoder().encode(updated)
            do { try db.save() } catch { db.rollback(); throw error }
            dismiss()
        } catch { message = error.localizedDescription }
    }
}
