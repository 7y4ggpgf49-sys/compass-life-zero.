import SwiftData
import SwiftUI
import CryptoKit
import EventKit
import UIKit

private struct SourceTiming: Codable, Equatable {
    var deadline = 15
    var event = 15
    var billDays = 1
    var billAt = 540
    var overdueAt = 600
    var financeAt = 1080
    var morning = 480
    var evening = 1200

    static let key = "compass.alerts.sourceTiming.v1"
    static var saved: Self {
        guard let data = UserDefaults.standard.data(forKey:key),
              let value = try? JSONDecoder().decode(Self.self,from:data),
              [value.billAt,value.overdueAt,value.financeAt,value.morning,value.evening].allSatisfy({ (0..<1440).contains($0) }),
              (0...1440).contains(value.deadline), (0...1440).contains(value.event), (0...14).contains(value.billDays)
        else { return Self() }
        return value
    }
}

@MainActor enum AlertSources {
    private static func key(_ text:String) -> String {
        SHA256.hash(data:Data(text.utf8)).prefix(16).map { String(format:"%02x",$0) }.joined()
    }

    private static func taskID(_ task:CompassTask) -> String {
        task.id.uuidString + "." + String(task.dueDate.timeIntervalSince1970.bitPattern) + "." + String(task.updatedAt.timeIntervalSince1970.bitPattern)
    }

    private static func time(_ minute:Int, on day:Date, calendar:Calendar) -> Date? {
        calendar.date(bySettingHour:minute/60,minute:minute%60,second:0,of:day,matchingPolicy:.nextTime,repeatedTimePolicy:.first,direction:.forward)
    }

    static func plans(now:Date) async throws -> [AlertPlan] {
        let hub = AlertHub.shared
        let timing = SourceTiming.saved
        let cal = Calendar.current
        let start = cal.startOfDay(for:now)
        guard let end = cal.date(byAdding:.day,value:8,to:start) else { return [] }
        let days = (0...7).compactMap { cal.date(byAdding:.day,value:$0,to:start) }
        var output = [AlertPlan]()
        var cutoff = now
        let prefs = hub.archive.prefs
        if AlertPolicy.adjusted(now,prefs) > now {
            let match = DateComponents(hour:prefs.start/60,minute:prefs.start%60,second:0)
            if let since = cal.nextDate(after:now.addingTimeInterval(1),matching:match,matchingPolicy:.nextTime,direction:.backward) {
                cutoff = since.addingTimeInterval(-1)
            }
        }
        var ids = Set<String>()
        func add(_ id:String, _ title:String, _ date:Date, _ kind:AlertKind) {
            guard date > cutoff, date < end, ids.insert(id).inserted else { return }
            if (kind == .task || kind == .calendar) && hub.archive.history.contains(where:{ $0.plan.id == id }) { return }
            output.append(AlertPlan(id:id,title:String(title.prefix(170)),date:date,kind:kind))
        }
        let kinds:[AlertKind] = [.task,.overdue,.bill,.calendar,.finance,.morning,.evening]
        guard kinds.contains(where:{ hub.isEnabled($0) }) else { return [] }
        let db = ModelContext(try CompassRebuiltApp.store.get())
        db.autosaveEnabled = false
        let morning = hub.isEnabled(.morning), evening = hub.isEnabled(.evening)
        let deadlines = hub.isEnabled(.task), late = hub.isEnabled(.overdue)
        if deadlines || late || morning || evening {
            let last = cal.date(byAdding:.day,value:1,to:end) ?? end
            let tasks = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { !$0.isComplete && $0.dueDate < last },sortBy:[SortDescriptor(\.dueDate)]))
            for task in tasks where deadlines || late {
                let due = task.dueDate
                if deadlines && due > cutoff {
                    let advance = due.addingTimeInterval(-Double(timing.deadline)*60)
                    add("task." + taskID(task),task.title + " · due " + due.formatted(date:.abbreviated,time:.shortened),advance > cutoff ? advance : due,.task)
                }
                if late {
                    let anchor = max(cutoff,due)
                    if let next = cal.nextDate(after:anchor,matching:DateComponents(hour:timing.overdueAt/60,minute:timing.overdueAt%60,second:0),matchingPolicy:.nextTime) {
                        add("overdue." + taskID(task) + "." + DailyHabit.key(next),"Overdue · " + task.title,next,.overdue)
                    }
                }
            }
            if morning || evening {
                for day in days {
                    guard let tomorrow = cal.date(byAdding:.day,value:1,to:day) else { continue }
                    let due = tasks.filter { $0.dueDate >= day && $0.dueDate < tomorrow }.count
                    let prior = tasks.filter { $0.dueDate < day }.count
                    if morning, let date = time(timing.morning,on:day,calendar:cal) {
                        add("morning." + DailyHabit.key(day),"Morning plan · \(due) open tasks due today, \(prior) earlier",date,.morning)
                    }
                    if evening, let date = time(timing.evening,on:day,calendar:cal) {
                        let upcoming = tasks.filter { cal.isDate($0.dueDate,inSameDayAs:tomorrow) }.count
                        add("evening." + DailyHabit.key(day),"Evening review · \(due+prior) open through today, \(upcoming) due tomorrow",date,.evening)
                    }
                }
            }
        }
        if hub.isEnabled(.bill) {
            let bills = try db.fetch(FetchDescriptor<CompassBill>(predicate:#Predicate { !$0.paid }))
            for bill in bills {
                guard let lead = cal.date(byAdding:.day,value:-timing.billDays,to:bill.due),
                      let requested = time(timing.billAt,on:lead,calendar:cal) else { continue }
                let due = cal.startOfDay(for:bill.due)
                let date = requested > cutoff ? requested : cal.nextDate(after:cutoff,matching:DateComponents(hour:timing.billAt/60,minute:timing.billAt%60,second:0),matchingPolicy:.nextTime)
                if let date {
                    let message = (cal.startOfDay(for:date) > due ? "Past due · " : "Bill · ") + bill.title + " · " + due.formatted(date:.abbreviated,time:.omitted)
                    add("bill." + key(bill.id) + "." + DailyHabit.key(due) + "." + DailyHabit.key(date),message,date,.bill)
                }
            }
        }
        if hub.isEnabled(.finance) {
            let prefs = UserDefaults.standard
            let weekly = prefs.integer(forKey:"vital.week")
            let monthly = prefs.integer(forKey:"compass.monthlyBudgetCents")
            let first = cal.date(byAdding:.day,value:-32,to:start) ?? start
            let expenses = try db.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate {
                $0.category == "Expense" && $0.created >= first
            }))
            for (period,cap,label) in [(Calendar.Component.weekOfYear,weekly,"Weekly"),(.month,monthly,"Monthly")] where cap > 0 {
                guard let window = cal.dateInterval(of:period,for:now) else { continue }
                let spent = expenses.filter { $0.created >= window.start && $0.created <= now }.reduce(Decimal.zero) { $0 + Decimal($1.amount) }
                guard spent >= Decimal(cap) else { continue }
                if let next = cal.nextDate(after:cutoff,matching:DateComponents(hour:timing.financeAt/60,minute:timing.financeAt%60,second:0),matchingPolicy:.nextTime),next < window.end {
                    add("finance." + label + "." + DailyHabit.key(next),label + " spending reached the budget limit. Review your recorded expenses.",next,.finance)
                }
            }
        }
        try Task.checkCancellation()
        // Authorization is only requested by the explicit action in the source panel.
        if hub.isEnabled(.calendar), EKEventStore.authorizationStatus(for:.event) == .fullAccess {
            let store = EKEventStore()
            let predicate = store.predicateForEvents(withStart:cutoff,end:end.addingTimeInterval(86400),calendars:nil)
            for event in store.events(matching:predicate) where event.status != .canceled && !event.isAllDay {
                guard let date = event.startDate, date > cutoff else { continue }
                let identity = event.calendarItemIdentifier + "." + String(date.timeIntervalSince1970.bitPattern)
                let lead = date.addingTimeInterval(-Double(timing.event)*60)
                let title = (event.title ?? "Calendar event") + " · " + date.formatted(date:.abbreviated,time:.shortened)
                add("calendar." + key(identity),title,lead > cutoff ? lead : date,.calendar)
            }
        }
        return output.sorted { $0.date == $1.date ? $0.id < $1.id : $0.date < $1.date }
    }

    // The notification router invokes this only after the app is authenticated.
    // The original due date and edit timestamp prevent stale actions after edits.
    static func complete(_ id:String) throws {
        let parts = id.split(separator:".",omittingEmptySubsequences:false)
        let invalid = VaultProblem("This alert no longer matches an open task. Review it in Planner.")
        guard UIApplication.shared.isProtectedDataAvailable, UIApplication.shared.applicationState == .active,
              parts.count >= 4, let uuid = UUID(uuidString:String(parts[1])) else { throw invalid }
        let db = ModelContext(try CompassRebuiltApp.store.get())
        db.autosaveEnabled = false
        let rows = try db.fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { $0.id == uuid }))
        guard rows.count == 1, let task = rows.first, !task.isComplete else { throw invalid }
        let token = taskID(task)
        if parts[0] == "task" {
            guard AlertHub.shared.isEnabled(.task), id == "task." + token else { throw invalid }
        } else {
            let now = Date()
            guard parts.count == 5, AlertHub.shared.isEnabled(.overdue), task.dueDate < now,
                  id == "overdue." + token + "." + String(parts[4]) else { throw invalid }
            let fields = parts[4].split(separator:"-").compactMap { Int($0) }
            let cal = Calendar(identifier:.gregorian)
            guard fields.count == 3,
                  let day = cal.date(from:DateComponents(year:fields[0],month:fields[1],day:fields[2])),
                  DailyHabit.key(day) == String(parts[4]), day <= now,
                  day >= cal.startOfDay(for:task.dueDate) else { throw invalid }
        }
        try TaskProgress.toggle(task,context:db)
    }
}

struct AlertSourcesPanel: View {
    @ObservedObject private var hub = AlertHub.shared
    @Environment(\.scenePhase) private var phase
    @State private var timing = SourceTiming.saved
    @State private var calendarAllowed = EKEventStore.authorizationStatus(for:.event) == .fullAccess
    @State private var status = ""
    @State private var busy = false

    var body:some View {
        CompassForm("AlertSourcesPanel",["Tasks", "Money", "Daily briefings"]) {
            let channels:[AlertKind] = [.task,.overdue,.bill,.calendar,.finance,.morning,.evening]
            let enabled = channels.filter { hub.isEnabled($0) }
            VStack(alignment:.leading,spacing:8) {
                Text("\(enabled.count) of \(channels.count) automatic sources").font(.headline)
                ProgressView(value:Double(enabled.count),total:Double(channels.count))
                Text(enabled.map(\.label).joined(separator:" · ")).font(.caption)
            }.padding().compassCard().fridayLens()
            Section {
                Text("Choose which records Compass may use for local alerts. Source switches apply immediately. Save timing changes below.")
                Text("Schedules use the latest saved records at refresh time. Schedules cover today and the next seven days. iOS may limit the number delivered.").font(.footnote)
            }
            Section("Tasks") {
                source(.task)
                lead("Before deadline",value:$timing.deadline)
                source(.overdue)
                clock("Follow-up time",value:$timing.overdueAt)
                Text("Unfinished tasks get a follow-up at the next check time after their deadline. Refreshing can schedule another check on a later day.").font(.footnote)
            }.id("Tasks")
            Section("Money") {
                source(.bill)
                Stepper("Days before due · \(timing.billDays)",value:$timing.billDays,in:0...14)
                clock("Bill check",value:$timing.billAt)
                Text("Uses unpaid bills. If the lead time passed, the next check includes bills still unpaid.").font(.footnote)
                source(.finance)
                clock("Spending review",value:$timing.financeAt)
                Text("Checks recorded weekly and monthly spending against 100% of your saved limits. The separate 90% alert in Spending plan can also be enabled.").font(.footnote)
                NavigationLink("Review spending limits") { VitalBudget() }
            }.id("Money")
            calendarSection
            Section("Daily briefings") {
                source(.morning)
                clock("Morning",value:$timing.morning)
                source(.evening)
                clock("Evening",value:$timing.evening)
                Text("Shows open tasks due today, earlier tasks and tomorrow’s workload. Counts are snapshots from the last refresh.").font(.footnote)
            }.id("Daily briefings")
            Section {
                Button("Save times and refresh") {
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            UserDefaults.standard.set(try JSONEncoder().encode(timing),forKey:SourceTiming.key)
                            await hub.refresh()
                            status = "Times saved. Check the alert dashboard for pending notifications."
                        } catch { status = error.localizedDescription }
                    }
                }
                if !status.isEmpty { Text(status) }
            }
        }
        .disabled(busy)
        .pageIdentity("AlertSourcesPanel").navigationTitle("Alert sources")
        .onChange(of:phase) { _,next in
            if next == .active { calendarAllowed = EKEventStore.authorizationStatus(for:.event) == .fullAccess }
        }
    }

    private var calendarSection:some View {
        Section("Apple Calendar") {
            source(.calendar)
            lead("Before event",value:$timing.event)
            Text("Includes timed events from all readable calendars, excluding cancellations and all-day entries. Requires full Calendar access.").font(.footnote)
            if !calendarAllowed {
                Button("Request Calendar access") {
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            calendarAllowed = try await EKEventStore().requestFullAccessToEvents()
                            if calendarAllowed { await hub.refresh(); status = "Calendar access granted." }
                            else { status = "Allow full Calendar access in iOS Settings. Other alerts remain available." }
                        } catch { status = error.localizedDescription }
                    }
                }
            }
        }
    }

    private func source(_ kind:AlertKind) -> some View {
        Toggle(kind.label,isOn:Binding(get:{ hub.isEnabled(kind) },set:{ value in
            busy = true
            Task {
                await hub.setEnabled(kind,value)
                busy = false
            }
        }))
    }

    private func lead(_ title:String,value:Binding<Int>) -> some View {
        Picker(title,selection:value) {
            ForEach([0,5,10,15,30,60,120,1440],id:\.self) { minutes in
                Text(minutes == 0 ? "At start" : minutes == 1440 ? "24 hours" : "\(minutes) min").tag(minutes)
            }
        }
    }

    private func clock(_ title:String,value:Binding<Int>) -> some View {
        let cal = Calendar.current
        return DatePicker(title,selection:Binding(get:{
            cal.date(bySettingHour:value.wrappedValue/60,minute:value.wrappedValue%60,second:0,of:Date()) ?? Date()
        },set:{ date in
            value.wrappedValue = cal.component(.hour,from:date)*60 + cal.component(.minute,from:date)
        }),displayedComponents:.hourAndMinute)
    }
}
