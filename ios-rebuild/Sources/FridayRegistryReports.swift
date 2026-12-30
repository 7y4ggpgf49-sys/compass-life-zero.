import Foundation
import SwiftData

extension FridayRegistry {
    static func list(_ rows:[String], empty:String) -> String {
        guard !rows.isEmpty else { return empty }
        let visible = rows.prefix(8).map { String($0.prefix(220)) }.joined(separator:"\n")
        return visible + (rows.count > 8 ? "\nAnd \(rows.count - 8) more." : "")
    }

    @MainActor static func records(_ area:Area,db:ModelContext) throws -> [DailyRecord] {
        let categories:[String]
        switch area {
        case .agents: categories = ["Mission report","Mission progress"]
        case .documents: categories = ["Indexed document"]
        case .studio: categories = ["Draft"]
        case .research: categories = ["Evidence note","Evidence review","Knowledge"]
        default: return []
        }
        let query = FetchDescriptor<DailyRecord>(predicate:#Predicate { categories.contains($0.category) },sortBy:[SortDescriptor(\.created,order:.reverse)])
        return try db.fetch(query)
    }

    @MainActor static func find(_ area:Area, query:String, db:ModelContext) throws -> String {
        let values: [String]
        switch area {
        case .memory:
            values = try db.fetch(FetchDescriptor<CompassMemory>()).filter { MemoryPolicy.permitted($0.id) }.map { $0.title + " • " + $0.content }
        case .tasks:
            values = try db.fetch(FetchDescriptor<CompassTask>(sortBy:[SortDescriptor(\.dueDate)])).map { $0.title + ($0.isComplete ? " • complete" : " • " + $0.dueDate.formatted()) }
        case .goals:
            values = try db.fetch(FetchDescriptor<CompassGoal>()).map { $0.title + " • " + $0.detail }
        default: values = try records(area,db:db).filter { $0.category != "Mission progress" }.map(\.note)
        }
        return list(values.filter { $0.localizedCaseInsensitiveContains(query) },empty:"No matching entries.")
    }

    @MainActor static func report(_ area: Area, extra:Bool,db:ModelContext) throws -> String {
        let now = Date()
        let cal = Calendar.current
        let start = cal.startOfDay(for:now)
        switch area {
        case .navigation:
            if extra {
                let ids = (UserDefaults.standard.string(forKey:"workspace.pins") ?? "").split(separator:",").compactMap { Int($0) }
                return list(ids.compactMap { id in WorkspaceEntry.all.first { $0.id == id }?.title },empty:"No pinned workspaces.")
            }
            return entries.map(\.summary).joined(separator:" • ")
        case .calendar: return "Ask to check today's calendar."
        case .tasks:
            if extra {
                let risks = try FridayRiskInspection.check(db)
                return list(risks.map { $0.reason + " • " + $0.solution },empty:"No detected task conflicts.")
            }
            let end = now.addingTimeInterval(86400)
            let items = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { !$0.isComplete && $0.dueDate <= end },sortBy:[SortDescriptor(\.dueDate)]))
            return list(items.map { $0.title + " • " + $0.dueDate.formatted() },empty:"Nothing overdue or due in the next 24 hours.")
        case .goals:
            let goals = try db.fetch(FetchDescriptor<CompassGoal>(predicate:#Predicate { !$0.isComplete }))
            let metrics = try db.fetch(FetchDescriptor<GoalMetric>(sortBy:[SortDescriptor(\.deadline)]))
            let rows: [String] = goals.compactMap { goal in
                guard let metric = metrics.first(where:{ $0.goalID == goal.id }) else { return extra ? nil : goal.title + " • no metric" }
                if extra && metric.deadline >= now { return nil }
                return "\(goal.title) • \(metric.achieved)/\(metric.target) \(metric.unit) • \(metric.deadline.formatted())"
            }
            return list(rows,empty:extra ? "No open goals with missed deadlines." : "No open goals.")
        case .reminders:
            let items = AlertHub.shared.archive.reminders.filter { $0.kind == .reminder && ($0.date >= now || $0.repeatRule != .once) }
            return list(items.map { $0.title + " • " + $0.date.formatted() + " • " + $0.repeatRule.rawValue },empty:"No saved Compass reminders.")
        case .finances:
            let since = extra ? (cal.dateInterval(of:.month,for:now)?.start ?? start) : start
            let expenses = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Expense" && $0.created >= since && $0.created <= now }))
            let total = expenses.reduce(Decimal.zero) { $0 + Decimal($1.amount) }
            let value = (total / 100).formatted(.currency(code:"USD"))
            if expenses.isEmpty { return extra ? "No expenses logged this month. Add a transaction or review CSV imports before estimating spending." : "No expenses logged today." }
            if !extra { return "Today • " + value + " in recorded expenses." }
            let limit = UserDefaults.standard.integer(forKey:"compass.monthlyBudgetCents")
            let remaining = ((Decimal(limit) - total) / 100).formatted(.currency(code:"USD"))
            let horizon = cal.date(byAdding:.day,value:7,to:now) ?? now
            let bills = try db.fetch(FetchDescriptor<CompassBill>(predicate:#Predicate { !$0.paid && $0.due <= horizon }))
            let due = bills.reduce(Decimal.zero) { $0 + Decimal($1.cents) }
            let billNote = bills.isEmpty ? "" : " Review \(bills.count) unpaid bills due by \(horizon.formatted(date:.abbreviated,time:.omitted)), including overdue bills, totaling " + (due/100).formatted(.currency(code:"USD")) + "."
            return "Month to date • " + value + " spent. " + (limit > 0 ? remaining + " remaining." : "No budget set.") + billNote
        case .health,.workouts:
            let since = area == .workouts && !extra ? (cal.date(byAdding:.day,value:-6,to:start) ?? start) : start
            let data = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.created >= since && $0.created <= now }))
            let labels = area == .workouts ? ["Training (min)"] : (extra ? ["Water (oz)"] : ["Water (oz)","Sleep (min)","Protein (g)","Training (min)"])
            let results = labels.map { name -> String in
                let matching = data.filter { $0.category == name }
                let total = matching.reduce(Decimal.zero) { $0 + Decimal($1.amount) }
                let keys = ["Water (oz)":"daily.water","Protein (g)":"daily.protein"]
                let target = keys[name].map { UserDefaults.standard.integer(forKey:$0) } ?? 0
                let goal = target > 0 ? " of " + String(target) : ""
                return name + " • " + (matching.isEmpty ? "not logged" : total.formatted()+goal)
            }
            return (since == start ? "Today in Daily log\n" : "Last seven days in Daily log\n") + results.joined(separator:"\n")
        case .memory:
            let notes = try db.fetch(FetchDescriptor<CompassMemory>(sortBy:[SortDescriptor(\.updatedAt,order:.reverse)])).filter { MemoryPolicy.permitted($0.id) }
            if extra { return list(notes.map(\.title),empty:"No eligible memory topics.") }
            let old = notes.filter { now.timeIntervalSince($0.updatedAt) > 90*86400 }
            return "\(notes.count) eligible memories. \(old.count) over 90 days old. Review them in Memory audit."
        case .research,.agents,.studio,.documents:
            let saved = try records(area,db:db)
            if area == .agents && extra {
                let states = saved.compactMap { MissionCheckpoint.read($0) }
                return list(states.map { "\($0.objective) • \($0.completed)/\($0.roles.count) saved" },empty:"No recoverable missions.")
            }
            let valid = saved.filter { $0.category != "Mission progress" }
            if area == .studio && extra { return valid.first.map { String($0.note.prefix(1200)) } ?? "No drafts." }
            if area == .research && !extra { return "\(valid.count) saved research entries. Say show recent findings or find research matching a topic." }
            return list(valid.map { $0.created.formatted() + " • " + String($0.note.prefix(100)) },empty:"No saved entries here.")
        case .tools: return "Open Tools for planning, finance, writing and creative utilities. For arithmetic, try calculate 15 percent of 80."
        case .settings:
            let rules = FridayAuthority.current
            guard rules.enabled else { return "Independent changes are disabled. Review action permissions in Settings." }
            return "Independent task creation allowed. Edits \(rules.edits ? "on" : "off"), projects \(rules.projects ? "on" : "off"), drafts \(rules.drafts ? "on" : "off"). Limit \(rules.limit) actions."
        case .notifications:
            let hub = AlertHub.shared
            if extra { return list(hub.upcoming.map { $0.title + " • " + $0.date.formatted() },empty:"No upcoming alerts currently listed.") }
            return "\(hub.unread) unread Compass alerts. \(hub.upcoming.count) upcoming. " + (hub.allowed ? "Notifications allowed." : "Check notification permission in Settings.")
        case .focus:
            let model = FocusClock.shared.model
            if extra {
                let totals = model.totals(on:now)
                return "Today • \(totals.minutes) focus minutes and \(totals.rounds) completed rounds."
            }
            guard let session = model.session else { return "No active focus timer." }
            return session.label + (session.pausedSeconds == nil ? " running" : " paused") + " • \(Int(session.remaining(now))) seconds remaining."
        case .workflows:
            let routines = try db.fetch(FetchDescriptor<CompassRoutine>(sortBy:[SortDescriptor(\.next)]))
            if extra { return list(routines.filter(\.paused).map(\.title),empty:"No paused routines.") }
            let allowed = RoutineRefresh.allowed
            let active = routines.filter { !$0.paused && allowed.contains($0.id.uuidString) }
            guard Stability.Service.automation.enabled else { return "Automatic runs are paused. Review Friday permissions to resume." }
            let recovery = WorkflowRecovery.shared
            guard recovery.notice.isEmpty else { return recovery.notice }
            let failures = recovery.delays.count
            let held = recovery.delays.values.filter(\.needsReview).count
            return "\(active.count) enabled routines approved for background refresh. \(failures) workflows pending retry, including \(held) requiring manual review. " + (RoutineRefresh.routinesEnabled ? "iOS decides refresh timing." : "Background routines are inactive.")
        }
    }
}
