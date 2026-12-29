import CryptoKit
import SwiftData
import UIKit

/// The foreground overlay calls this only while unlocked. Suggestions are
/// deterministic local lookups; they never start chat, speech or an action.
@MainActor enum FridayPersonality {
    private typealias Policy = FridayPersonalityPolicy
    private static let prefs = UserDefaults.standard
    private static let historyKey = "friday.initiative.receipts"
    private static var pending: Policy.Receipt?

    private static func flag(_ key:String, fallback:Bool = false) -> Bool {
        prefs.object(forKey:"friday.initiative." + key) as? Bool ?? fallback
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
        guard flag("enabled") else { return false }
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

    static func suggestion(db:ModelContext,area:String) throws -> String? {
        pending = nil
        let place = area.lowercased()
        guard allowsInitiative, !["settings","privacy","password","lock","vault","security"].contains(where:{ place.contains($0) }) else { return nil }
        let now = Date(), records = history
        let style = FridayStyle.current()
        let details = flag("details")
        let formal = style.tone == .direct || style.tone == .professional
        var candidates:[Policy.Candidate] = []
        var context = Policy.words(area)
        func add(_ id:String,_ score:Int,_ text:String) {
            let token = SHA256.hash(data:Data(id.utf8)).prefix(16).map { String(format:"%02x",$0) }.joined()
            candidates.append(.init(token:token,score:score,text:text))
        }
        func deadline(_ id:String,_ name:String,_ date:Date,_ score:Int) {
            let minutes = max(1,Int(ceil(date.timeIntervalSince(now)/60)))
            let when = minutes == 1 ? "a minute" : "\(minutes) minutes"
            let time = date.formatted(date:.omitted,time:.shortened)
            let line = formal || records.count.isMultiple(of:2) ? "\(name) is due in \(when)." : "\(name) is due at \(time). You have \(when) left."
            add("\(id).\(date.timeIntervalSince1970)",score + (minutes <= 15 ? 30 : 0),line)
        }
        if flag("tasks",fallback:true) {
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
        guard let choice = Policy.choose(candidates,history:records,now:now) else { return nil }
        pending = .init(token:choice.token,date:now)
        return choice.text
    }
}
