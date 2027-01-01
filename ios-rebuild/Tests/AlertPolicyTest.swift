import Foundation

@main enum AlertPolicyTest {
    static func main() throws {
        precondition(AlertKind.task.destination == 15 && AlertKind.overdue.destination == 15)
        precondition(AlertKind.bill.destination == 37 && AlertKind.finance.destination == 21)
        precondition(AlertKind.calendar.destination == 17 && AlertKind.focus.destination == 67)
        precondition(AlertKind.reminder.destination == nil && AlertKind.test.destination == nil)
        var cal = Calendar(identifier:.gregorian)
        cal.timeZone = TimeZone(identifier:"America/New_York")!
        func at(_ day:Int,_ hour:Int) -> Date {
            cal.date(from:DateComponents(year:2026,month:3,day:day,hour:hour))!
        }
        for status in [0,1,5,-1] { precondition(!AlertPolicy.authorized(status)) }
        for status in [2,3,4] { precondition(AlertPolicy.authorized(status)) }
        var state = AlertArchive()
        precondition(state.prefs.quietMinutes == 0)
        state.prefs.quiet = true
        precondition(state.prefs.quietMinutes == 540)
        precondition(AlertPolicy.adjusted(at(7,22),state.prefs,calendar:cal) == at(8,7))
        precondition(AlertPolicy.adjusted(at(8,7),state.prefs,calendar:cal) == at(8,7))
        state.prefs.start = 600
        state.prefs.end = 720
        precondition(AlertPolicy.adjusted(at(7,10),state.prefs,calendar:cal) == at(7,12))
        let daily = AlertPlan(id:"a",title:"daily",date:at(7,11),kind:.reminder,repeatRule:.daily)
        let weekly = AlertPlan(id:"b",title:"weekly",date:at(7,15),kind:.reminder,repeatRule:.weekly)
        let sample = AlertPlan(id:"test-once",title:"once",date:at(7,13),kind:.reminder)
        precondition(ScheduleFilter.once.visible([weekly,sample,daily]) == [sample])
        precondition(ScheduleFilter.repeating.visible([weekly,sample,daily]) == [daily,weekly])
        precondition(ScheduleFilter.all.visible([weekly,sample,daily]) == [daily,sample,weekly])
        precondition(state.prefs.quietMinutes == 120)
        let past = AlertPlan(id:"c",title:"past",date:at(4,9),kind:.focus)
        for topic in ReminderTopic.allCases {
            var plan = daily
            plan.topic = topic.rawValue
            let dated = AlertPolicy.plans([plan],archive:state,now:at(7,8),capacity:3,calendar:cal)
            precondition(dated.count == 3 && dated.allSatisfy{$0.destination == topic.destination})
            let native = AlertPolicy.plans([plan],archive:AlertArchive(),now:at(7,8),capacity:3,calendar:cal,nativeRepeats:true)
            precondition(native.count == 1 && native[0].destination == topic.destination)
            precondition(plan.duplicates(plan) && !daily.duplicates(plan))
        }
        var unknown = daily
        unknown.topic = "open an external URL"
        precondition(unknown.destination == nil)
        state.reminders = [daily,weekly,past]
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at:url) }
        try JSONEncoder().encode(state).write(to:url,options:.atomic)
        var restored = try JSONDecoder().decode(AlertArchive.self,from:Data(contentsOf:url))
        precondition(restored.reminders == state.reminders && restored.prefs.quiet)
        let plans = AlertPolicy.plans(restored.reminders,archive:restored,now:at(7,9),capacity:4,calendar:cal)
        precondition(plans.map(\.date) == [at(7,12),at(7,15),at(8,12),at(9,12)])
        precondition(AlertPolicy.plans([daily,daily],archive:restored,now:at(10,14),capacity:1,calendar:cal).first?.date == at(11,12))
        precondition(AlertPolicy.plans([weekly],archive:restored,now:at(9,15),capacity:1,calendar:cal).first?.date == at(14,15))
        precondition(AlertPolicy.plans([weekly],archive:restored,now:at(9,15),capacity:0,calendar:cal).isEmpty)
        let delayed = AlertPlan(id:"focus.1",title:"Round",date:at(7,12),kind:.focus,original:"focus.1")
        restored.scheduled = [delayed]
        precondition(AlertPolicy.reconcileSources([],archive:restored,now:at(7,11),calendar:cal) == [delayed])
        precondition(AlertPolicy.reconcileSources([],archive:restored,now:at(7,13),calendar:cal).isEmpty)
        restored.prefs.quiet = false
        let native = AlertPolicy.plans([weekly,daily],archive:restored,now:at(7,10),capacity:64,calendar:cal,nativeRepeats:true)
        precondition(native.count == 2 && native.first?.repeatRule == .daily && native.last?.repeatRule == .weekly)
        var future = daily
        future.date = at(10,11)
        precondition(AlertPolicy.systemRepeat(future,now:at(7,10),calendar:cal) == nil)
        restored.prefs.enabled.remove(.reminder)
        precondition(AlertPolicy.plans(restored.reminders,archive:restored,now:at(7,9),capacity:64,calendar:cal).isEmpty)
        restored.record(daily,delivered:at(7,12))
        restored.record(daily,delivered:at(7,12),action:"Dismissed")
        precondition(restored.history.count == 1 && restored.history[0].read)
        for n in 0...170 { restored.record(weekly,delivered:at(8,12).addingTimeInterval(Double(n))) }
        precondition(restored.history.count == 150)
        print("Local schedules, quiet hours, DST, access policy, persistence, unread state and recovery passed")
    }
}
