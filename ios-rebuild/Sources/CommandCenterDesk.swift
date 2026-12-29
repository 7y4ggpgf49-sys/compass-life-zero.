import SwiftUI
import SwiftData
import UserNotifications
import EventKit

struct CommandCenterDesk: View {
    @Environment(\.modelContext) private var db
    @EnvironmentObject private var voice: CompassVoice
    @Query(sort: \CompassTask.dueDate) private var tasks: [CompassTask]
    @Query(sort: \CompassGoal.updatedAt) private var goals: [CompassGoal]
    @Query(sort: \DailyRecord.created, order: .reverse) private var records: [DailyRecord]
    @Query(sort: \CompassBill.due) private var bills: [CompassBill]
    @Query private var plans:[TaskPlan]
    @AppStorage("friday.evening") private var automatic = false
    @AppStorage("friday.backgroundReviews") private var duringRefresh = false
    @AppStorage("friday.monitor") private var monitor = false
    @State private var status = ""
    @State private var playback: Task<Void, Never>?

    var body: some View {
        let pulse = FridayPulse.summary(tasks, goals, records, bills, plans)
        CompassList("CommandCenterDesk",["Needs attention", "Work with Friday", "Reviews and alerts"]) {
            Section("Needs attention") {
                Text(verbatim: pulse)
                Button("Save current review") {
                    do {
                        let context = ModelContext(db.container)
                        context.insert(DailyRecord("Evening review", pulse, 0))
                        try context.save()
                        status = "Saved in Daily log."
                    } catch { status = error.localizedDescription }
                }
            }.id("Needs attention")
            Section("Work with Friday") {
                NavigationLink("Offline coach and corrections") { FridayCoaching() }
                NavigationLink("Memory audit and history") { FridayMemoryAudit() }
                NavigationLink("Read alerts aloud") { FridayAlertReader() }
                NavigationLink("Unanswered messages") { FridayReplyDesk() }
                NavigationLink("Plan my day and projects") { FridayDayDesk() }
                NavigationLink("Replies, dates and follow-ups") { FridayFollowUps() }
                NavigationLink("Compare decisions and learn from results") { FridayDecisionDesk() }
                NavigationLink("Time audit and improvement plans") { FridayTimeAudit() }
                NavigationLink("People and memory history") { FridayMemoryDesk() }
                NavigationLink("Specialists and mission recovery") { SpecialistDesk() }
                NavigationLink("Review and repair routines") { RoutineDesk() }
            }.id("Work with Friday")
            Section("Reviews and alerts") {
                Toggle("Prepare an evening review", isOn: $automatic)
                Text("When Compass is unlocked after 6 PM, save one summary per day in Daily log. It includes names, tasks and spending.").font(.caption)
                if monitor {
                    Button("Turn off attention alerts", role: .destructive) {
                        monitor = false
                        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["friday.attention"])
                    }
                } else {
                    Button("Enable daily attention alerts") {
                        Task {
                            do {
                                monitor = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert,.sound])
                                if monitor { try FridayPulse.process(db.container) }
                                status = monitor ? "Attention checks enabled." : "Allow notifications in Settings."
                            } catch { status = error.localizedDescription }
                        }
                    }
                }
                if automatic || monitor {
                    Toggle("Allow reviews during background refresh",isOn:$duringRefresh)
                    Text("iOS decides when to run. Reviews can use your stored tasks, bills, goals and expenses when device protection allows.").font(.caption)
                }
                Text("Checks while unlocked for overdue tasks, upcoming bills, inactive goals and increased expenses. Notifications use generic text.").font(.caption)
                Button(playback == nil ? "Read delivered Compass notifications aloud" : "Stop reading") {
                    if let playback { playback.cancel(); voice.stop(); return }
                    playback = Task { @MainActor in
                        defer { playback = nil }
                        let alerts = await UNUserNotificationCenter.current().deliveredNotifications()
                        let lines = alerts.sorted { $0.date > $1.date }.prefix(10).map { $0.request.content.title + ". " + $0.request.content.body }
                        do { try await voice.speak(lines.isEmpty ? "No delivered Compass notifications." : lines.joined(separator:"\n")) }
                        catch { if !Task.isCancelled { status = error.localizedDescription } }
                    }
                }
                if !status.isEmpty { Text(status) }
                if let review = records.first(where: { $0.category == "Evening review" }) {
                    DisclosureGroup("Last review • " + review.created.formatted()) { Text(verbatim: review.note) }
                }
            }.id("Reviews and alerts")
        }
        .pageIdentity("CommandCenterDesk").navigationTitle("Command center")
        .onDisappear { if playback != nil { playback?.cancel(); voice.stop() } }
    }
}

@MainActor enum FridayPulse {
    static func summary(_ tasks:[CompassTask], _ goals:[CompassGoal], _ records:[DailyRecord], _ bills:[CompassBill], _ plans:[TaskPlan]) -> String {
        let calendar = Calendar.current
        let now = Date()
        let today = calendar.startOfDay(for: now)
        let week = calendar.date(byAdding:.day, value:-6, to:today) ?? today
        let previous = calendar.date(byAdding:.day, value:-7, to:week) ?? week
        let soon = calendar.date(byAdding:.day, value:3, to:today) ?? today
        let pending = tasks.filter { !$0.isComplete && $0.dueDate < now }
        let inactive = goals.filter { !$0.isComplete && $0.updatedAt < week }
        let unpaid = bills.filter { !$0.paid && $0.due < soon }
        var current: Decimal = 0
        var last: Decimal = 0
        for entry in records where entry.category == "Expense" && entry.created <= now && entry.created >= previous {
            if entry.created >= week { current += Decimal(entry.amount) } else { last += Decimal(entry.amount) }
        }
        let finished = tasks.filter { $0.isComplete && calendar.isDateInToday($0.updatedAt) }
        var rows = ["\(finished.count) completed tasks updated today • \(pending.count) overdue"]
        let upcoming = tasks.filter { !$0.isComplete && $0.dueDate >= now && $0.dueDate < now.addingTimeInterval(86400) }
        let effort = upcoming.reduce(0) { $0 + FridayStrategy.estimatedMinutes($1.title,samples:[]) }
        if effort > 360 { rows.append("Capacity warning • roughly \(effort) minutes due in 24 hours. Move lower-priority work.") }
        if let first = upcoming.min(by: { $0.dueDate < $1.dueDate }), first.dueDate.timeIntervalSince(now) < Double(FridayStrategy.estimatedMinutes(first.title,samples:[]) * 60) {
            rows.append("Deadline at risk • \(first.title). Check the estimate or reschedule.")
        }
        if let first = pending.min(by: { $0.dueDate < $1.dueDate }) { rows.append("Start with the oldest overdue task • " + first.title) }
        if let bill = unpaid.min(by: { $0.due < $1.due }) { rows.append("\(unpaid.count) unpaid through the next two days • Check " + bill.title) }
        if let goal = inactive.first { rows.append("\(inactive.count) goals unchanged for a week • Add a milestone for " + goal.title) }
        let change = ((current - last) / 100).formatted(.currency(code:"USD"))
        rows.append("Recorded spending • " + (current / 100).formatted(.currency(code:"USD")) + " in seven days, change " + change + " vs prior week.")
        if current > last && last > 0 { rows.append("Review the increase against your budget.") }
        if let month = calendar.dateInterval(of:.month,for:now), let days = calendar.range(of:.day,in:.month,for:now)?.count {
            let expenses = records.filter { $0.category == "Expense" && $0.created >= month.start && $0.created <= now }
            let spent = expenses.reduce(Decimal.zero) { $0 + Decimal($1.amount) }
            let dueThisMonth = bills.filter { !$0.paid && $0.due >= month.start && $0.due < month.end }
            let dueTotal = dueThisMonth.reduce(Decimal.zero) { $0 + Decimal($1.cents) }
            if let warning = FridayDiagnostics.budgetRisk(limit:UserDefaults.standard.integer(forKey:"compass.monthlyBudgetCents"),
                                                           spent:spent, remainingBills:dueTotal, day:calendar.component(.day,from:now), days:days) {
                rows.append(warning.reason + " • " + warning.solution)
            }
        }
        let risks = FridayRiskInspection.check(tasks:tasks,plans:plans,logs:records)
        for risk in risks.prefix(3) { rows.append(risk.reason + " • " + risk.solution) }
        if risks.count > 3 { rows.append("Additional risks are available in Friday permissions.") }
        return rows.joined(separator:"\n")
    }

    static var background:Bool {
        let prefs = UserDefaults.standard
        return prefs.bool(forKey:"friday.backgroundReviews") && (prefs.bool(forKey:"friday.monitor") || prefs.bool(forKey:"friday.evening"))
    }
    static func process(_ container:ModelContainer) throws {
        if UIApplication.shared.applicationState == .active { try FridayMemoryAudit.capture(container) }
        let prefs = UserDefaults.standard
        let date = DailyHabit.key(.now)
        let evening = prefs.bool(forKey:"friday.evening") && Calendar.current.component(.hour,from:.now) >= 18
        let alert = prefs.bool(forKey:"friday.monitor") && prefs.string(forKey:"friday.alert.last") != date
        guard evening || alert else { return }
        let db = ModelContext(container)
        let key = "evening:" + date
        let existing = try db.fetchCount(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.sourceID == key }))
        guard alert || existing == 0 else { return }
        let report = try summary(db.fetch(FetchDescriptor<CompassTask>()), db.fetch(FetchDescriptor<CompassGoal>()),
                                 db.fetch(FetchDescriptor<DailyRecord>()), db.fetch(FetchDescriptor<CompassBill>()), db.fetch(FetchDescriptor<TaskPlan>()))
        if evening && existing == 0 {
            let record = DailyRecord("Evening review", report, 0)
            record.sourceID = key
            db.insert(record)
            try db.save()
        }
        if alert && report.components(separatedBy:"\n").count > 2 {
            let content = UNMutableNotificationContent()
            content.title = "Compass"
            content.body = "Friday found items to review in Command center."
            content.sound = .default
            let request = UNNotificationRequest(identifier:"friday.attention",content:content,trigger:nil)
            UNUserNotificationCenter.current().add(request) { error in
                if error == nil { UserDefaults.standard.set(date,forKey:"friday.alert.last") }
            }
        }
    }
}

private struct FridayFollowUps: View {
    @Environment(\.modelContext) private var db
    @Query(sort:\CompassTask.dueDate) private var tasks:[CompassTask]
    @State private var kind = "Awaiting reply"
    @State private var title = ""
    @State private var due = Date().addingTimeInterval(86400)
    @State private var status = ""
    @State private var alert = false
    @State private var tracked: UUID?
    private let kinds = ["Awaiting reply", "Important date", "Follow up"]
    var body: some View {
        CompassForm("FridayFollowUps",["New tracker", "Check back on an existing task"]) {
            ScrollView(.horizontal,showsIndicators:false) {
                HStack {
                    ForEach(kinds,id:\.self) { option in
                        let number = tasks.filter { !$0.isComplete && $0.title.hasPrefix(option + " • ") }.count
                        Button { kind = option } label: {
                            VStack { Text(number.formatted()).font(.title2.bold()); Text(option).font(.caption) }
                                .padding(12).compassCard()
                        }.buttonStyle(.plain)
                    }
                }
            }
            Section("New tracker") {
                Picker("Type", selection:$kind) { ForEach(kinds,id:\.self) { Text($0) } }
                TextField("Person, message, date or task",text:$title).guideField("Person, message, date or task",empty:title.isEmpty)
                DatePicker("Follow up",selection:$due,in:Date.now...)
                Toggle("Notify on this iPhone",isOn:$alert)
                Button("Add to Planner") {
                    let name = kind + " • " + title.trimmingCharacters(in:.whitespacesAndNewlines)
                    let record = CompassTask(title:name,dueDate:due)
                    let context = ModelContext(db.container)
                    context.insert(record)
                    do {
                        try context.save()
                        title = ""
                        status = "Saved."
                        if alert { schedule(record.id, date: due) }
                    } catch { status = error.localizedDescription }
                }.disabled(title.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || due <= Date())
                Text("Track outstanding messages manually. Mark the task done when the reply arrives. Scheduled alerts keep their original time.").font(.caption)
                Text(status)
            }.id("New tracker")
            Section("Check back on an existing task") {
                Picker("Task",selection:$tracked) {
                    Text("Choose open task").tag(nil as UUID?)
                    ForEach(tasks.filter { !$0.isComplete }) { task in
                        Text(task.title).tag(Optional(task.id))
                    }
                }
                if let tracked {
                    DatePicker("Check back",selection:$due,in:Date.now...)
                    Button("Schedule or replace check-in") { schedule(tracked,date:due) }
                    Button("Cancel check-in",role:.destructive) {
                        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:["friday.follow." + tracked.uuidString])
                        status = "Check-in cancelled."
                    }
                    Text("The check-in uses this time even if you finish or reschedule the task.").font(.caption)
                }
            }.id("Check back on an existing task")
            ForEach(kinds,id:\.self) { label in
                Section(label) {
                    ForEach(tasks.filter { !$0.isComplete && $0.title.hasPrefix(label + " • ") }) { task in
                        Text(task.title)
                        Text(task.dueDate.formatted()).foregroundStyle(.secondary).fridayLens(.deadline)
                        Button("Mark resolved") {
                            do {
                                try TaskProgress.toggle(task,context:db)
                                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:["friday.follow." + task.id.uuidString])
                            } catch { status = error.localizedDescription }
                        }
                    }
                }
            }
        }.pageIdentity("FridayFollowUps").navigationTitle("Follow-ups")
    }

    private func schedule(_ id: UUID, date: Date) {
        Task {
            do {
                let center = UNUserNotificationCenter.current()
                guard try await center.requestAuthorization(options:[.alert,.sound]) else { status = "Saved without notification. Allow notifications in Settings."; return }
                let content = UNMutableNotificationContent()
                content.title = "Compass"
                content.body = "A follow-up is due. Open Command center."
                content.sound = .default
                let items = try ModelContext(db.container).fetch(FetchDescriptor<CompassTask>(predicate:#Predicate { $0.id == id && !$0.isComplete }))
                guard date > .now, !items.isEmpty else { status = "Check the saved item and follow-up time."; return }
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval:max(1,date.timeIntervalSinceNow), repeats:false)
                try await center.add(UNNotificationRequest(identifier:"friday.follow." + id.uuidString,content:content,trigger:trigger))
                status = "Saved with alert."
            } catch { status = "Saved without alert. " + error.localizedDescription }
        }
    }
}
