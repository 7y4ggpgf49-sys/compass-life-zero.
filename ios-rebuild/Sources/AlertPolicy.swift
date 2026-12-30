import Foundation

enum AlertKind:String,Codable,CaseIterable,Identifiable {
    case reminder, focus, task, overdue, bill, finance, calendar, morning, evening, location, test
    var destination:Int? {
        switch self {
        case .task,.overdue: return 15
        case .calendar: return 17
        case .bill: return 37
        case .finance: return 21
        case .morning,.evening: return 48
        case .focus: return 67
        default: return nil
        }
    }
    var id:String { rawValue }
    var label:String {
        switch self {
        case .reminder: return "Reminders"
        case .focus: return "Focus sessions"
        case .task: return "Task deadlines"
        case .overdue: return "Overdue tasks"
        case .bill: return "Bills"
        case .finance: return "Spending"
        case .calendar: return "Calendar"
        case .morning: return "Morning briefing"
        case .evening: return "Evening briefing"
        case .location: return "Location"
        case .test: return "Test"
        }
    }
}
enum AlertRepeat:String,Codable,CaseIterable { case once, daily, weekly }
// Raw topic is optional so older archives and unknown future values remain readable.
enum ReminderTopic:String,CaseIterable {
    case general = "Focus and alerts", workout = "Workout", hydration = "Hydration", nutrition = "Nutrition"
    case goal = "Goals", habit = "Habits", research = "Research", workflow = "Workflow recovery"
    case budget = "Budget", subscription = "Subscriptions", friday = "Friday command center"
    var destination:Int? {
        switch self {
        case .general:return nil
        case .workout:return 27
        case .hydration:return 8
        case .nutrition:return 27
        case .goal:return 16
        case .habit:return 5
        case .research:return 11
        case .workflow:return 60
        case .budget:return 21
        case .subscription:return 37
        case .friday:return 50
        }
    }
}
struct AlertPlan:Identifiable,Codable,Equatable {
    let id:String
    let title:String
    var date:Date
    let kind:AlertKind
    var repeatRule:AlertRepeat = .once
    var original:String? = nil
    var topic:String? = nil
    var destination:Int? {
        kind == .reminder ? topic.flatMap(ReminderTopic.init(rawValue:))?.destination : kind.destination
    }
    func duplicates(_ other:Self) -> Bool {
        kind == .reminder && other.kind == kind && original == nil && other.original == nil &&
        topic == other.topic && repeatRule == other.repeatRule &&
        title.localizedCaseInsensitiveCompare(other.title) == .orderedSame &&
        abs(date.timeIntervalSince(other.date)) < 1
    }
}
struct AlertReceipt:Identifiable,Codable {
    let id:String
    let plan:AlertPlan
    let date:Date
    var read:Bool
    var action:String
}
struct AlertPreferences:Codable {
    var enabled:Set<AlertKind> = [.reminder,.focus,.location,.test]
    var quiet = false
    var start = 22*60
    var end = 7*60
    var sound = true
    var haptics = true
    var previews = false
    var snooze = 10
    var badge = false
}
struct AlertRegion:Identifiable,Codable {
    let id:String
    let title:String
    let latitude,longitude,radius:Double
    let arrival,recurring:Bool
    var registered = false
}
struct AlertArchive:Codable {
    var places:[AlertRegion] = []
    var reminders:[AlertPlan] = []
    var history:[AlertReceipt] = []
    var approvals:[String] = []
    var prefs = AlertPreferences()
    var scheduled:[AlertPlan] = []
    mutating func record(_ plan:AlertPlan, delivered:Date, action:String = "") {
        let key = plan.id + "/" + String(Int(delivered.timeIntervalSince1970))
        if let i = history.firstIndex(where:{ $0.id == key }) {
            if !action.isEmpty { history[i].read = true; history[i].action = action }
        } else {
            history.insert(AlertReceipt(id:key,plan:plan,date:delivered,read:!action.isEmpty,action:action),at:0)
        }
        history.sort { $0.date > $1.date }
        history = Array(history.prefix(150))
    }
}
enum AlertPolicy {
    static func authorized(_ status:Int) -> Bool { [2,3,4].contains(status) }
    static func adjusted(_ date:Date,_ prefs:AlertPreferences,calendar:Calendar = .current) -> Date {
        guard prefs.quiet, prefs.start != prefs.end else { return date }
        let minute = calendar.component(.hour,from:date)*60 + calendar.component(.minute,from:date)
        let within = prefs.start < prefs.end ? minute >= prefs.start && minute < prefs.end : minute >= prefs.start || minute < prefs.end
        guard within else { return date }
        return calendar.nextDate(after:date,matching:DateComponents(hour:prefs.end/60,minute:prefs.end%60,second:0),matchingPolicy:.nextTime) ?? date
    }
    // Retain a delayed boundary when its source rolls to tomorrow during quiet hours.
    static func reconcileSources(_ fresh:[AlertPlan], archive:AlertArchive, now:Date, calendar:Calendar = .current) -> [AlertPlan] {
        var entries = Dictionary(fresh.map { ($0.id,$0) },uniquingKeysWith:{ first,_ in first })
        let quietEnd = adjusted(now,archive.prefs,calendar:calendar)
        if quietEnd > now {
            for previous in archive.scheduled where previous.date == quietEnd && previous.original == previous.id {
                guard [.focus,.morning,.evening].contains(previous.kind) else { continue }
                if entries[previous.id] == nil { entries[previous.id] = previous }
            }
        }
        return Array(entries.values)
    }

    // Use a single system repeat when the next matching wall time equals the selected
    // start. Future starts and quiet-hour shifts use dated requests until eligible.
    static func systemRepeat(_ plan:AlertPlan,now:Date,calendar:Calendar = .current) -> DateComponents? {
        guard plan.repeatRule != .once else { return nil }
        let fields:Set<Calendar.Component> = plan.repeatRule == .daily ? [.hour,.minute,.second] : [.weekday,.hour,.minute,.second]
        let match = calendar.dateComponents(fields,from:plan.date)
        guard let next = calendar.nextDate(after:now,matching:match,matchingPolicy:.nextTime),
              abs(next.timeIntervalSince(plan.date)) < 1 else { return nil }
        return match
    }

    static func plans(_ entries:[AlertPlan],archive:AlertArchive,now:Date,capacity:Int,calendar:Calendar = .current,nativeRepeats:Bool = false) -> [AlertPlan] {
        guard capacity > 0 else { return [] }
        var result = [String:AlertPlan]()
        for entry in entries where archive.prefs.enabled.contains(entry.kind) {
            var date = entry.date
            let step = entry.repeatRule == .weekly ? 7 : 1
            if entry.repeatRule != .once && date < now {
                let age = calendar.dateComponents([.day],from:date,to:now).day ?? 0
                date = calendar.date(byAdding:.day,value:max(0,age/step-1)*step,to:date) ?? date
            }
            for _ in 0..<(entry.repeatRule == .once ? 1 : min(68,capacity+4)) {
                let due = adjusted(date,archive.prefs,calendar:calendar)
                let key = entry.repeatRule == .once ? entry.id : entry.id + "." + String(Int(date.timeIntervalSince1970))
                if due > now {
                    if nativeRepeats && !archive.prefs.quiet && entry.repeatRule != .once {
                        var next = entry
                        next.date = due
                        next.original = entry.id
                        if systemRepeat(next,now:now,calendar:calendar) != nil {
                            result[entry.id] = next
                            break
                        }
                    }
                    result[key] = AlertPlan(id:key,title:entry.title,date:due,kind:entry.kind,original:entry.original ?? entry.id,topic:entry.topic)
                }
                guard entry.repeatRule != .once, let next = calendar.date(byAdding:.day,value:step,to:date) else { break }
                date = next
            }
        }
        return Array(result.values.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }.prefix(capacity))
    }
}

enum ScheduleFilter:String,CaseIterable {
    case all = "All", once = "Once", repeating = "Repeating"
    func visible(_ plans:[AlertPlan]) -> [AlertPlan] {
        plans.filter { plan in
            switch self {
            case .all:return true
            case .once:return plan.repeatRule == .once
            case .repeating:return plan.repeatRule != .once
            }
        }.sorted { a,b in a.date == b.date ? a.id < b.id : a.date < b.date }
    }
}
extension AlertPreferences {
    var quietMinutes:Int { quiet ? (end-start+1440)%1440 : 0 }
}
