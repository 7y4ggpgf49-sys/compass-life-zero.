import SwiftData
import SwiftUI
import UserNotifications
import UIKit

@MainActor enum VitalMonitor {
    static let prefs = UserDefaults.standard
    static var background:Bool { prefs.bool(forKey:"vital.monitor.bg") && enabled }
    static var enabled:Bool {
        ["money","goals","plan","optimize"].contains { prefs.bool(forKey:"vital.monitor." + $0) }
    }
    static let notice = "compass.vital.review"
    private static var busy = false
    private static var last = Date.distantPast
    static func check(_ container:ModelContainer, background:Bool, force:Bool = false) async {
        guard enabled, !busy, !Task.isCancelled, UIApplication.shared.isProtectedDataAvailable,
              background ? Self.background && UIApplication.shared.applicationState == .background : UIApplication.shared.applicationState == .active,
              force || Date().timeIntervalSince(last) >= 300 else { return }
        busy = true
        defer { busy = false }
        do {
            let db = ModelContext(container)
            db.autosaveEnabled = false
            let now = Date()
            let first = Vital.start(56,now:now)
            var categories = ["Progress review"]
            if prefs.bool(forKey:"vital.monitor.optimize") { categories.append("Routine adjustment") }
            if prefs.bool(forKey:"vital.monitor.money") { categories += ["Expense","Income"] }
            if prefs.bool(forKey:"vital.monitor.plan") {
                categories += ["Adaptive plan","Training (min)","Mood (1–10)","Soreness","Fatigue","Water (oz)","Protein (g)","Learning (min)"]
            }
            let allowed = categories
            let recent = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate {
                $0.created >= first && $0.created <= now && allowed.contains($0.category)
            }))
            let today = Calendar.current.startOfDay(for:now)
            let key = DailyHabit.key(now)
            var review = [String]()
            var steps = [String]()
            if prefs.bool(forKey:"vital.monitor.money") {
                let changes = try money(db,recent:recent,now:now)
                review += changes
                if !changes.isEmpty { steps.append("Review the largest flagged expense or upcoming payment.") }
            }
            if prefs.bool(forKey:"vital.monitor.goals") {
                let changes = try goals(db,now:now)
                review += changes
                if let first = changes.first { steps.append("Schedule one checkpoint · " + first) }
            }
            if prefs.bool(forKey:"vital.monitor.plan") {
                let plan = try improvement(db,rows:recent,now:now) + steps
                write("Adaptive plan",text:plan.joined(separator:"\n"),db:db,existing:recent,today:today)
            }
            if prefs.bool(forKey:"vital.monitor.optimize") && !prefs.bool(forKey:"compass.pauseRoutines") {
                try optimize(db,now:now,existing:recent)
            }
            let summary = review.isEmpty ? "No active warnings in enabled checks." : review.joined(separator:"\n")
            write("Progress review",text:summary,db:db,existing:recent,today:today)
            try Task.checkCancellation()
            guard UIApplication.shared.isProtectedDataAvailable else { return }
            if db.hasChanges { try db.save() }
            last = now
            prefs.set("Checked " + now.formatted(),forKey:"vital.monitor.status")
            let center = UNUserNotificationCenter.current()
            let hub = AlertHub.shared
            guard !review.isEmpty, prefs.bool(forKey:"vital.monitor.notify"),hub.isEnabled(.reminder) else {
                center.removePendingNotificationRequests(withIdentifiers:[notice])
                return
            }
            guard prefs.string(forKey:"vital.monitor.sent") != key else { return }
            let settings = await center.notificationSettings()
            guard AlertPolicy.authorized(settings.authorizationStatus.rawValue),
                  prefs.bool(forKey:"vital.monitor.notify"),hub.isEnabled(.reminder),
                  !Task.isCancelled, enabled else { return }
            let content = UNMutableNotificationContent()
            content.title = "Compass"
            content.body = "Your progress review has items to check. Open Life tracker."
            if hub.archive.prefs.sound { content.sound = .default }
            let delivery = AlertPolicy.adjusted(now.addingTimeInterval(8),hub.archive.prefs)
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval:max(5,delivery.timeIntervalSinceNow),repeats:false)
            try await center.add(UNNotificationRequest(identifier:notice,content:content,trigger:trigger))
            if prefs.bool(forKey:"vital.monitor.notify") && hub.isEnabled(.reminder) { prefs.set(key,forKey:"vital.monitor.sent") }
            else { center.removePendingNotificationRequests(withIdentifiers:[notice]) }
        } catch {
            if !Task.isCancelled { prefs.set("Check incomplete · " + error.localizedDescription,forKey:"vital.monitor.status") }
        }
    }

    private static func write(_ kind:String,text:String,db:ModelContext,existing:[DailyRecord],today:Date) {
        if let old = existing.first(where:{ $0.category == kind && $0.created >= today }) {
            if old.note != text { old.note = text }
        } else { db.insert(DailyRecord(kind,text,0)) }
    }

    static func flags(_ rows:[DailyRecord],now:Date) -> [VitalAnalysis.Flag] {
        let cal = Calendar.current
        let first = Vital.start(56,now:now)
        let entries = rows.filter { $0.category == "Expense" && $0.created >= first && $0.created <= now }.map {
            VitalAnalysis.Purchase(merchant:$0.note,cents:$0.amount,day:cal.startOfDay(for:$0.created))
        }
        let saved = prefs.integer(forKey:"vital.monitor.minimum")
        let ignored = Set(rows.filter { $0.category == "Essential merchant" }.map(\.note))
        return VitalAnalysis.flags(entries,since:Vital.start(28,now:now),minimum:saved > 0 ? saved : 1000).filter { !ignored.contains($0.id) }
    }

    private static func money(_ db:ModelContext,recent:[DailyRecord],now:Date) throws -> [String] {
        let recentStart = Vital.start(7,now:now)
        let pastStart = Vital.start(14,now:now)
        var lines = [String]()
        for kind in ["Income","Expense"] {
            let current = Vital.total(recent,kind,from:recentStart)
            let prior = Vital.total(recent,kind,from:pastStart)-current
            let change = kind == "Income" ? prior-current : current-prior
            if prior > 0 && change >= max(1000,prior/4) {
                lines.append(kind + (kind == "Income" ? " down " : " up ") + Vital.usd(change) + " in 7 days vs previous 7. Check for missing records.")
            }
        }
        let end = Calendar.current.date(byAdding:.day,value:4,to:Calendar.current.startOfDay(for:now)) ?? now
        let count = try db.fetchCount(FetchDescriptor<CompassBill>(predicate:#Predicate { !$0.paid && $0.due < end }))
        if count > 0 { lines.append("\(count) unpaid bills overdue or due within three days.") }
        let targets = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Savings target" }))
        for target in targets {
            guard let fields = target.documentTags, fields.count == 2, let stamp = Double(fields[0]),
                  stamp.isFinite, let saved = Int(fields[1]), saved >= 0, saved < target.amount else { continue }
            if stamp <= now.addingTimeInterval(7*86400).timeIntervalSince1970 {
                lines.append("Savings deadline within a week or overdue · " + target.note + " · " + Vital.usd(target.amount-saved) + " left.")
            }
        }
        let essential = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Essential merchant" }))
        if let top = flags(recent + essential,now:now).first {
            lines.append("Review " + top.id + " · " + Vital.usd(top.total) + " · " + top.reasons.joined(separator:", "))
        }
        return lines
    }

    private static func goals(_ db:ModelContext,now:Date) throws -> [String] {
        let goals = try db.fetch(FetchDescriptor<CompassGoal>(predicate:#Predicate { !$0.isComplete }))
        let metrics = try db.fetch(FetchDescriptor<GoalMetric>(sortBy:[SortDescriptor(\.deadline)]))
        var warnings = [String]()
        for goal in goals {
            guard let metric = metrics.first(where:{ $0.goalID == goal.id }), metric.target > 0 else {
                if now.timeIntervalSince(goal.updatedAt) >= 14*86400 { warnings.append("No goal update in two weeks · " + goal.title) }
                continue
            }
            guard metric.achieved < metric.target else { continue }
            let days = Calendar.current.dateComponents([.day],from:now,to:metric.deadline).day ?? 0
            let duration = max(1,metric.deadline.timeIntervalSince(goal.createdAt))
            let expected = now.timeIntervalSince(goal.createdAt)/duration
            let ratio = Double(metric.achieved)/Double(metric.target)
            if days <= 7 || ratio + 0.1 < expected {
                let detail = metric.deadline < now ? "Past deadline" : days <= 7 ? "Due soon" : "Behind even pace"
                let rate = Int(ceil(Double(metric.target-metric.achieved)/Double(max(1,days))))
                warnings.append(detail + " · " + goal.title + " · \(metric.target-metric.achieved) \(metric.unit) left" + (days > 0 ? " · aim for \(rate) per day" : ""))
            }
        }
        return warnings
    }

    private static func improvement(_ db:ModelContext,rows:[DailyRecord],now:Date) throws -> [String] {
        let cal = Calendar.current
        let boundary = Vital.start(7,now:now)
        let earlier = Vital.start(14,now:now)
        var steps = [String]()
        let habits = try db.fetch(FetchDescriptor<DailyHabit>(sortBy:[SortDescriptor(\.title)]))
        let keys = (0..<14).compactMap { cal.date(byAdding:.day,value:-$0,to:now).map(DailyHabit.key) }
        for habit in habits {
            let done = Set(habit.days)
            let current = done.intersection(keys.prefix(7)).count
            let prior = done.intersection(keys.dropFirst(7)).count
            let aim = VitalAnalysis.target(current:current,desired:habit.target,prior:prior,possible:7)
            steps.append("\(habit.title) · \(prior) → \(current) days. Try \(aim) days next week.")
        }
        let tasks = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { $0.dueDate >= earlier && $0.dueDate <= now }))
        let current = tasks.filter { $0.dueDate >= boundary }
        let done = current.filter(\.isComplete).count
        let focus = current.isEmpty || done * 2 < current.count ? 1 : 3
        steps.append("Focus · \(done)/\(current.count) recent tasks complete. Pick \(focus) priorities for tomorrow.")
        let recent = rows.filter { $0.created >= boundary }
        let exercise = Set(recent.filter { $0.category == "Training (min)" && $0.amount > 0 }.map { DailyHabit.key($0.created) }).count
        let strain = recent.contains { ["Soreness","Fatigue"].contains($0.category) && $0.amount >= 7 }
        steps.append(strain ? "Recovery · high strain recorded. Plan rest and review before training." : "Movement · \(exercise) active days logged. Choose a comfortable session or recovery day.")
        for (kind,pref) in [("Water (oz)","daily.water"),("Protein (g)","daily.protein")] {
            let target = prefs.integer(forKey:pref)
            guard target > 0 else { continue }
            let daily = Dictionary(grouping:recent.filter { $0.category == kind }) { DailyHabit.key($0.created) }
            let hits = daily.values.filter { group in group.reduce(0) { $0 + $1.amount } >= target }.count
            steps.append("\(kind) · target reached on \(hits) of \(daily.count) logged days. " + (hits >= 5 ? "Keep your routine." : "Plan the next check-in around a meal."))
        }
        let learning = Vital.total(recent,"Learning (min)")
        if learning > 0 { steps.append("Learning · \(learning) minutes logged. Reserve one \(min(30,max(5,learning/7))) minute review session.") }
        let mood = recent.filter { $0.category == "Mood (1–10)" }
        let low = mood.filter { $0.amount <= 4 }.count
        steps.append(low >= 2 ? "Wellbeing · repeated low ratings. Make time to check in with someone you trust." : "Wellbeing · review the situations behind your mood check-ins.")
        return steps
    }

    private static func optimize(_ db:ModelContext,now:Date,existing:[DailyRecord]) throws {
        let ids = Set(prefs.stringArray(forKey:"vital.monitor.routines") ?? [])
        guard !ids.isEmpty else { return }
        let routines = try db.fetch(FetchDescriptor<CompassRoutine>(sortBy:[SortDescriptor(\.next)]))
        let from = Vital.start(28,now:now)
        let until = now.addingTimeInterval(48*3600)
        let tasks = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { $0.dueDate >= from && $0.dueDate <= until }))
        let completions = tasks.filter { $0.isComplete && $0.updatedAt <= now && $0.updatedAt >= from }.map(\.updatedAt)
        let upcoming = tasks.filter { !$0.isComplete }.map(\.dueDate)
        for item in routines where ids.contains(item.id.uuidString) && !item.paused && item.manualOnly != true && item.interval > 0 {
            guard item.next > now, item.next <= now.addingTimeInterval(86400),
                  let rule = try? RoutinePolicy.read(item.policyData), rule.sequential != true, rule.eventName.isEmpty,
                  rule.allowedDays.contains(Calendar.current.component(.weekday,from:item.next)) else { continue }
            let key = item.id.uuidString + "." + DailyHabit.key(item.next)
            guard !existing.contains(where:{ $0.category == "Routine adjustment" && $0.documentTags?.first == key }) else { continue }
            let other = routines.filter { !$0.paused && $0.id != item.id }.map(\.next)
            let next = VitalAnalysis.bestTime(item.next,now:now,occupied:upcoming + other,completed:completions,duration:item.steps.count*rule.spacing)
            guard next != item.next else { continue }
            let note = item.title + " · " + item.next.formatted() + " → " + next.formatted()
            db.insert(Vital.tagged("Routine adjustment",note,0,[key,item.id.uuidString,String(item.next.timeIntervalSince1970),String(next.timeIntervalSince1970)]))
            item.next = next
        }
    }
}
