import Foundation
import SwiftData
import EventKit
import UIKit

extension FridayRegistry {
    static let routes = Dictionary(WorkspaceEntry.all.map { ($0.id,$0.title) },uniquingKeysWith:{ first,_ in first })
    static func validRoute(_ entry:WorkspaceEntry) -> Bool {
        let name = entry.title
        return routes[entry.id] == name &&
            resolve("Open "+name,routes:routes) == .destination(entry.id) &&
            resolve("Pin "+name,routes:routes) == .pin(entry.id,true) &&
            resolve("Unpin this page",context:name,routes:routes) == .pin(entry.id,false)
    }
    static func suggestions(for context:String?,pins:String) -> [String] {
        guard let context,let route = routes.first(where:{ $0.value == context }) else {
            return quickCommands(for:context)
        }
        let pinned = pins.split(separator:",").contains(Substring(String(route.key)))
        var result = [(pinned ? "Unpin " : "Pin ") + route.value,"Help with this page"]
        if let area = entry(for:context),area.workspace == route.key {
            result.insert(area.summary,at:0)
        }
        if [5,15,16,35,65].contains(route.key) { result.insert("Check my next move",at:0) }
        return result
    }
    struct Reply {
        let message:String
        var destination:WorkspaceEntry? = nil
    }

    @MainActor static func handle(_ input:String, context:String?, db:ModelContext, actions:FridayActions, calendar:CompassCalendar) async throws -> Reply? {
        guard !actions.waiting, let request = resolve(input,context:context,routes:routes) else { return nil }
        try Task.checkCancellation()
        let store = ModelContext(db.container)
        store.autosaveEnabled = false
        switch request {
        case .nextMove:
            let focus = try LifePulse.priorities(store)
            return Reply(message:focus.summary)
        case .reviewTime(let days):
            // Keep health and money out of the transcript and AI history.
            let trends = try LifePulse.review(store,days:days,money:false,health:false)
            let comparison = trends.isEmpty ? "No recorded work or learning time for either period." : trends.map(\.description).joined(separator:"\n")
            let focus = try LifePulse.priorities(store)
            return Reply(message:"Last \(days) complete days compared with the previous \(days).\n" + comparison + "\n" + focus.summary)
        case .help(let message): return Reply(message:message)
        case .destination(let id):
            guard let entry = WorkspaceEntry.all.first(where:{ $0.id == id }) else { return Reply(message:"That workspace isn't available in this build.") }
            return Reply(message:"Opening " + entry.title + ".",destination:entry)
        case .pin(let id,let adding):
            guard let entry = WorkspaceEntry.all.first(where:{ $0.id == id }) else { return Reply(message:"This workspace is unavailable.") }
            let before = UserDefaults.standard.string(forKey:"workspace.pins") ?? ""
            let wasPinned = before.split(separator:",").contains(Substring(String(id)))
            if wasPinned == adding { return Reply(message:entry.title + (adding ? " is already pinned." : " is already unpinned.")) }
            let verb = adding ? "Pin " : "Unpin "
            return Reply(message:actions.proposeRegistry(verb + entry.title + " in More?") {
                let defaults = UserDefaults.standard
                let key = "workspace.pins"
                guard (defaults.string(forKey:key) ?? "") == before else { return "Your pins changed. Review them in More before trying again." }
                let value = pinList(before,id:id,adding:adding)
                defaults.set(value,forKey:key)
                guard defaults.string(forKey:key) == value else { throw CocoaError(.fileWriteUnknown) }
                return entry.title + (adding ? " pinned." : " unpinned.")
            })
        case .calculate(let text):
            guard let number = calculate(text) else { return Reply(message:"Try calculate 15 percent of 80, or calculate 90 divided by 3.") }
            return Reply(message:number.formatted(.number.precision(.significantDigits(1...12))))
        case .timer(let pause):
            let timer = FocusClock.shared
            guard let session = timer.model.session else { return Reply(message:"No active focus timer.") }
            guard (session.pausedSeconds == nil) == pause else { return Reply(message:pause ? "The timer is already paused." : "The timer is already running.") }
            return Reply(message:actions.proposeRegistry((pause ? "Pause " : "Resume ") + session.label + "?") {
                guard timer.model.session == session else { return "The timer changed. Check it before trying again." }
                await timer.togglePause()
                guard let current = timer.model.session, current.id == session.id, (current.pausedSeconds != nil) == pause else {
                    return "Could not verify the timer change. Check Focus sessions."
                }
                return pause ? "Timer paused." : "Timer resumed."
            })
        case .markLatest:
            let hub = AlertHub.shared
            guard let alert = hub.archive.history.first(where:{ !$0.read }) else { return Reply(message:"No unread Compass alerts.") }
            return Reply(message:actions.proposeRegistry("Mark the \(alert.plan.kind.label) alert from \(alert.date.formatted()) as read?") {
                guard hub.archive.history.contains(where:{ $0.id == alert.id && !$0.read }) else { return "The alert changed. Nothing to update." }
                hub.mark(alert.id)
                try hub.save()
                guard hub.archive.history.contains(where:{ $0.id == alert.id && $0.read }) else { throw CocoaError(.fileWriteUnknown) }
                return "Marked the Compass alert as read."
            })
        case .routine(let title,let pause):
            let matches = try store.fetch(FetchDescriptor<CompassRoutine>()).filter { $0.title.localizedCaseInsensitiveCompare(title) == .orderedSame }
            guard matches.count == 1, let routine = matches.first else { return Reply(message:"Use the exact name of one existing routine.") }
            guard routine.paused != pause else { return Reply(message:pause ? "Already paused." : "Already active.") }
            let id = routine.id, name = routine.title, steps = routine.steps, next = routine.next, policy = routine.policyData
            let prompt = (pause ? "Pause " : "Resume ") + name + "? Next due " + next.formatted() + ". Steps • " + steps.joined(separator:", ") + (pause ? "" : ". Previously authorized runs may start when due.")
            return Reply(message:actions.proposeRegistry(prompt) {
                let context = ModelContext(db.container)
                context.autosaveEnabled = false
                let query = FetchDescriptor<CompassRoutine>(predicate:#Predicate { $0.id == id })
                guard let current = try context.fetch(query).first, current.title == name, current.steps == steps,
                      current.next == next, current.policyData == policy, current.paused != pause else { return "The routine changed. Ask again." }
                current.paused = pause
                try context.save()
                let verify = ModelContext(db.container)
                guard try verify.fetch(query).first?.paused == pause else { throw CocoaError(.fileWriteUnknown) }
                return name + (pause ? " paused." : " resumed.")
            })
        case .capture(let area,let text):
            return Reply(message:try propose(area,text:text,db:store,actions:actions))
        case .find(let area,let text):
            return Reply(message:try find(area,query:text,db:store))
        case .summary(let area), .secondary(let area):
            let extra = request == .secondary(area)
            if area == .calendar || (area == .reminders && extra) {
                let period: AgendaPeriod = area == .reminders ? .week : (extra ? .tomorrow : .today)
                guard let range = period.interval() else { return Reply(message:"Could not resolve the date range.") }
                let label = area == .reminders ? "Read pending Apple reminders for seven days?" : "Read Apple Calendar events for \(extra ? "tomorrow" : "today")?"
                return Reply(message:actions.proposeRegistry(label) {
                    if area == .reminders {
                        let results = try await calendar.reminders(in:range)
                        return list(results.map(\.display),empty:"No open reminders in that period.")
                    }
                    let events = try await calendar.events(in:range)
                    return list(events.map { ($0.title ?? "Untitled") + " • " + $0.startDate.formatted() },empty:"No events that day.")
                })
            }
            return Reply(message:try report(area,extra:extra,db:store))
        }
    }
}
