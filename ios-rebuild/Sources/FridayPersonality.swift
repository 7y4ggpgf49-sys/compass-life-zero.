import CryptoKit
import EventKit
import SwiftData
import UIKit

/// The foreground overlay calls this only while unlocked. Suggestions are
/// local candidates. Only selected conversation starters can use on-device writing.
@MainActor enum FridayPersonality {
    private typealias Policy = FridayPersonalityPolicy
    private static let prefs = UserDefaults.standard
    private static let historyKey = "friday.initiative.receipts"
    private static var pending: Policy.Receipt?
    private(set) static var topic = ""
    static func feedback(_ category:String,accepted:Bool) {
        guard !category.isEmpty else { return }
        let key = "friday.initiative.affinity." + category
        let value = Policy.preference(prefs.integer(forKey:key),accepted:accepted)
        prefs.set(value,forKey:key)
        let window = "friday.initiative.time." + String(Calendar.current.component(.hour,from:Date())/4)
        prefs.set(Policy.preference(prefs.integer(forKey:window),accepted:accepted),forKey:window)
        if !accepted {
            prefs.set(Date().addingTimeInterval(Double(max(1,-value))*1800).timeIntervalSince1970,
                      forKey:"friday.initiative.cooldown." + category)
        }
    }

    private static func flag(_ key:String, fallback:Bool = false) -> Bool {
        let name = "friday.initiative." + key
        return prefs.object(forKey:name) == nil ? fallback : prefs.bool(forKey:name)
    }
    private static func number(_ key:String,_ fallback:Int) -> Int {
        prefs.object(forKey:"friday.initiative." + key) as? Int ?? fallback
    }

    static var isQuiet:Bool {
        guard UIApplication.shared.applicationState == .active,
              UIApplication.shared.isProtectedDataAvailable, !UIScreen.main.isCaptured else { return true }
        let now = Date()
        if prefs.double(forKey:"friday.initiative.pauseUntil") > now.timeIntervalSince1970 { return true }
        if let session = FocusClock.shared.model.session, !session.isBreak,
           session.pausedSeconds == nil, session.remaining(now) > 0 { return true }
        let alert = AlertHub.shared.archive.prefs
        let calendar = Calendar.current
        let minute = calendar.component(.hour,from:now)*60 + calendar.component(.minute,from:now)
        if alert.quiet && alert.start != alert.end && Policy.quiet(minute:minute,start:alert.start,end:alert.end) { return true }
        return flag("quiet",fallback:true) && Policy.quiet(minute:minute,start:number("start",1320),end:number("end",420))
    }

    private static var history:[Policy.Receipt] {
        guard let data = prefs.data(forKey:historyKey) else { return [] }
        return (try? JSONDecoder().decode([Policy.Receipt].self,from:data)) ?? []
    }

    static var allowsInitiative:Bool {
        guard flag("enabled",fallback:true) else { return false }
        return Policy.allowed(now:Date(),enabled:true,silenced:isQuiet,interval:number("interval",60),
                              limit:number("limit",3),records:history)
    }

    static func didPresent() {
        defer { pending = nil }
        let now = Date()
        guard let choice = pending, now.timeIntervalSince(choice.date) < 60 else { return }
        var records = history.filter { now.timeIntervalSince($0.date) < 172800 }
        records.append(.init(token:choice.token,date:now))
        if let data = try? JSONEncoder().encode(records) { prefs.set(data,forKey:historyKey) }
    }

    static func suggestion(db:ModelContext,area:String,greeting:Bool = false,hasChat:Bool = false) throws -> String? {
        pending = nil
        let place = area.lowercased()
        guard allowsInitiative, !["settings","privacy","password","lock","vault","security"].contains(where:{ place.contains($0) }) else { return nil }
        let now = Date(), records = history
        let style = FridayStyle.current()
        let details = flag("details")
        let formal = style.tone == .direct || style.tone == .professional
        var candidates:[Policy.Candidate] = []
        var topics:[String:String] = [:]
        var context = Policy.words(area)
        func add(_ id:String,_ score:Int,_ text:String) {
            let token = SHA256.hash(data:Data(id.utf8)).prefix(16).map { String(format:"%02x",$0) }.joined()
            let category = String(id.prefix(while:{ $0 != "." }))
            let preference = number("affinity." + category,0)
            let frequency = category == "casual" || category == "hello" ? 0 : number("recommend",0)
            let window = number("time." + String(Calendar.current.component(.hour,from:now)/4),0)
            let rank = Policy.adjusted(score,affinity:preference,frequency:frequency) + (score >= 85 ? 0 : window*5)
            if frequency < 0 && score < 35 && category != "hello" && category != "casual" { return }
            if score < 85 && (prefs.double(forKey:"friday.initiative.cooldown." + category) > now.timeIntervalSince1970 || rank <= 0) { return }
            topics[token] = category
            candidates.append(.init(token:token,score:rank,text:text))
        }
        func deadline(_ id:String,_ name:String,_ date:Date,_ score:Int) {
            let minutes = max(1,Int(ceil(date.timeIntervalSince(now)/60)))
            let when = minutes == 1 ? "a minute" : "\(minutes) minutes"
            let time = date.formatted(date:.omitted,time:.shortened)
            let line = formal || records.count.isMultiple(of:2) ? "\(name) is due in \(when)." : "\(name) is due at \(time). You have \(when) left."
            add("\(id).\(date.timeIntervalSince1970)",score + (minutes <= 15 ? 30 : 0),line)
        }
        if flag("tasks",fallback:true) {
            if !greeting && (place.contains("planner") || place.contains("tasks") || place.contains("goals")) {
                let focus = try LifePulse.priorities(db)
                if let next = focus.next, focus.unlocked > 0 {
                    let title = Policy.title(next.title,allowed:details) ?? "a prerequisite"
                    let suffix = focus.unlocked == 1 ? "task" : "tasks"
                    add("task.unlock.\(next.id)",64,"Finishing \(title) would unblock \(focus.unlocked) other \(suffix). Want to plan the next hour?")
                }
            }
            let end = now.addingTimeInterval(7200)
            var upcoming = FetchDescriptor<CompassTask>(predicate:#Predicate { !$0.isComplete && $0.dueDate > now && $0.dueDate <= end },sortBy:[SortDescriptor(\.dueDate)])
            upcoming.fetchLimit = 6
            for task in try db.fetch(upcoming) {
                context.formUnion(Policy.words(task.title))
                let name = Policy.title(task.title,allowed:details) ?? "A task"
                let minutes = Int(task.dueDate.timeIntervalSince(now)/60)
                deadline("task.\(task.id)",name,task.dueDate,85 - minutes/5 + (place.contains("planner") ? 5 : 0))
            }
            let yesterday = now.addingTimeInterval(-86400)
            var overdue = FetchDescriptor<CompassTask>(predicate:#Predicate { !$0.isComplete && $0.dueDate > yesterday && $0.dueDate <= now },sortBy:[SortDescriptor(\.dueDate,order:.reverse)])
            overdue.fetchLimit = 1
            if let task = try db.fetch(overdue).first {
                let name = Policy.title(task.title,allowed:details) ?? "A recent task"
                let next = style.curious && !formal ? "Would a new time help?" : "Review it in Planner."
                add("task.\(task.id).\(task.dueDate.timeIntervalSince1970)",50,"\(name) is overdue. \(next)")
            }
        }
        if flag("reminders",fallback:true) {
            let archive = AlertHub.shared.archive
            let reminders = archive.reminders.filter { $0.kind == .reminder }
            for alert in AlertPolicy.plans(reminders,archive:archive,now:now,capacity:6) where alert.date.timeIntervalSince(now) <= 3600 {
                let name = Policy.title(alert.title,allowed:details) ?? "A reminder"
                let minutes = Int(alert.date.timeIntervalSince(now)/60)
                deadline("reminder.\(alert.id)",name,alert.date,85 - minutes/5)
            }
        }
        if flag("goals") {
            let end = now.addingTimeInterval(172800)
            var query = FetchDescriptor<GoalMetric>(predicate:#Predicate { $0.deadline >= now && $0.deadline <= end },sortBy:[SortDescriptor(\.deadline)])
            query.fetchLimit = 8
            for metric in try db.fetch(query) where metric.achieved < metric.target {
                let id = metric.goalID
                var request = FetchDescriptor<CompassGoal>(predicate:#Predicate { $0.id == id && !$0.isComplete })
                request.fetchLimit = 1
                guard let goal = try db.fetch(request).first else { continue }
                context.formUnion(Policy.words(goal.title))
                let name = Policy.title(goal.title,allowed:details) ?? "An open goal"
                let when = metric.deadline.formatted(date:.abbreviated,time:.omitted)
                let next = style.tone == .warm ? "Even a small step counts." : "Check progress in Goals."
                add("goal.\(id).\(metric.deadline.timeIntervalSince1970)",place.contains("goal") ? 65 : 40,"\(name) is due \(when). \(next)")
            }
        }
        if flag("memory"), !context.isEmpty {
            let grants = MemoryAllowance.list(prefs.data(forKey:"friday.grants.v1") ?? Data())
            for grant in grants.prefix(8) {
                let id = grant.id
                var request = FetchDescriptor<CompassMemory>(predicate:#Predicate { $0.id == id })
                request.fetchLimit = 2
                let notes = try db.fetch(request)
                guard notes.count == 1, let note = notes.first, grant.allows(note) else { continue }
                let words = Policy.words(note.title + " " + String(note.content.prefix(800)))
                let overlap = words.intersection(context).subtracting(["this","that","with","from","your","have","into"])
                guard !overlap.isEmpty else { continue }
                let name = Policy.title(note.title,allowed:details) ?? "An approved note"
                let next = style.curious && !formal ? "Want to revisit it?" : "See Memories to review it."
                add("note.\(id).\(grant.revision.timeIntervalSince1970)",min(55,25+overlap.count*5),"\(name) may be relevant here. \(next)")
            }
        }
        if flag("calendar"),EKEventStore.authorizationStatus(for:.event) == .fullAccess {
            let store = EKEventStore()
            let end = now.addingTimeInterval(6*3600)
            let events = store.events(matching:store.predicateForEvents(withStart:now,end:end,calendars:nil))
                .filter { !$0.isAllDay && $0.availability != .free && $0.status != .canceled }
                .sorted { $0.startDate < $1.startDate }
            for (first,second) in zip(events,events.dropFirst()) {
                let minutes = Int(second.startDate.timeIntervalSince(first.endDate)/60)
                if minutes < 0 {
                    let time = second.startDate.formatted(date:.omitted,time:.shortened)
                    add("conflict.\(second.startDate.timeIntervalSince1970)",92,"Two events overlap at \(time). Would you like to review the conflict in Planner?")
                } else if minutes >= 25 && first.endDate > now {
                    let time = first.endDate.formatted(date:.omitted,time:.shortened)
                    add("gap.\(first.endDate.timeIntervalSince1970)",32,"There’s a \(minutes)-minute gap between calendar events at \(time). Would a short focus session fit?")
                }
            }
        }
        if flag("goals") {
            var metrics = FetchDescriptor<GoalMetric>(sortBy:[SortDescriptor(\.deadline)])
            metrics.fetchLimit = 40
            for metric in try db.fetch(metrics) where metric.target > 0 && metric.achieved > 0 {
                let fraction = min(1,Double(metric.achieved)/Double(metric.target))
                let milestone = Int(4*fraction)*25
                guard milestone > 0 else { continue }
                let id = metric.goalID
                var query = FetchDescriptor<CompassGoal>(predicate:#Predicate { $0.id == id })
                query.fetchLimit = 1
                guard let goal = try db.fetch(query).first else { continue }
                let name = Policy.title(goal.title,allowed:details) ?? "One of your goals"
                add("progress.\(id).\(milestone)",38,"\(name) has reached \(Int(100*fraction))%. Want to review what helped?")
            }
        }
        let hour = Calendar.current.component(.hour,from:now)
        let period = hour < 12 ? "morning" : (hour < 17 ? "afternoon" : "evening")
        let weekday = now.formatted(.dateTime.weekday(.wide))
        var welcome = "Good \(period)"
        if greeting && flag("name") {
            let key = ProfileInterview.name
            let names = try db.fetch(FetchDescriptor<CompassMemory>(predicate:#Predicate { $0.title == key }))
            if names.count == 1, let note = names.first,MemoryPolicy.permitted(note.id),
               let label = Policy.title(note.content,allowed:true) { welcome += ", " + label }
        }
        if greeting {
            let opener = hasChat && style.curious ? "\(welcome). Would you like to pick up our saved conversation?" : formal ? "\(welcome)." : "\(welcome). How’s your \(weekday) going?"
            add("hello.\(period)",22,opener)
        }
        if flag("setup",fallback:true),flag("tasks",fallback:true) {
            var query = FetchDescriptor<CompassTask>()
            query.fetchLimit = 1
            if try db.fetch(query).isEmpty {
                add("setup.planner",16,"Planner has no tasks yet. What would you like to get done this \(period)?")
            }
        }
        if !greeting,flag("setup",fallback:true),let page = WorkspaceKnowledge.guide(area),page.route != nil {
            add("workspace." + page.title,22,page.advice)
        }
        if !greeting && flag("casual",fallback:true) && !formal && style.curious {
            let preference = number("affinity.casual",0)
            let line = FridayDialogue.starter(period:period,weekday:weekday,playful:style.wit > 0 && preference >= 0,
                                              previous:prefs.string(forKey:"friday.lastStarter"))
            add("casual.\(period)",12,line)
        }
        guard let choice = Policy.choose(candidates,history:records,now:now) else { return nil }
        pending = .init(token:choice.token,date:now)
        topic = topics[choice.token] ?? ""
        if topic == "casual" { prefs.set(choice.text,forKey:"friday.lastStarter") }
        if greeting && topic != "hello" { return welcome + ". " + choice.text }
        return choice.text
    }
}
