import SwiftData
import SwiftUI
import UserNotifications

struct VitalBudget: View {
    @Environment(\.modelContext) private var db
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Expense" },sort:\DailyRecord.created,order:.reverse) private var expenses:[DailyRecord]
    @Query(sort:\CompassBill.due) private var bills:[CompassBill]
    @AppStorage("compass.monthlyBudgetCents") private var month = 0
    @AppStorage("vital.week") private var week = 0
    @AppStorage("vital.alerts") private var alerts = false
    @AppStorage("vital.background") private var background = false
    @State private var weekly = ""
    @State private var monthly = ""
    @State private var subscription = ""
    @State private var fee = ""
    @State private var due = Date()
    @State private var balance = ""
    @State private var buffer = ""
    @State private var price = ""
    @State private var status = ""
    @State private var days = 30
    private let cal = Calendar.current
    private func spent(_ component:Calendar.Component) -> Int {
        Vital.total(expenses,"Expense",from:cal.dateInterval(of:component,for:Date())?.start ?? .now)
    }
    private var alertKey:String { VitalAlerts.key(expenses,weekly:week,monthly:month) }
    private func notify() async {
        do { try await VitalAlerts.check(db.container) }
        catch { status = error.localizedDescription }
    }
    var body: some View {
        CompassForm {
            if !status.isEmpty { Text(status) }
            Section("Current budgets") {
                bar("Week",spent(.weekOfYear),week)
                bar("Month",spent(.month),month)
                if !alertKey.isEmpty {
                    Label("Recorded spending reached at least 90% of a limit.",systemImage:"exclamationmark.triangle").foregroundStyle(.orange)
                }
                VitalMoneyField("Weekly limit", $weekly)
                VitalMoneyField("Monthly limit", $monthly)
                Button("Update limits") {
                    guard let w = Vital.amount(weekly), let m = Vital.amount(monthly) else { status = "Check dollar amounts."; return }
                    if !weekly.isEmpty { week = w }
                    if !monthly.isEmpty { month = m }
                    weekly = ""; monthly = ""; status = "Updated."
                    if AlertHub.shared.isEnabled(.finance) { Task { await AlertHub.shared.refresh() } }
                }.disabled(weekly.isEmpty && monthly.isEmpty)
                Text("Blank leaves a limit unchanged. Enter 0 to disable it.").font(.caption)
                Button(alerts ? "Turn off budget alerts" : "Enable 90% spending alerts") {
                    if alerts {
                        alerts = false
                        background = false
                        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers:["vital.budget"])
                    } else {
                        Task {
                            do {
                                alerts = try await UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound])
                                if !alerts { status = "Enable notifications in Settings." }
                                await notify()
                            } catch { status = error.localizedDescription }
                        }
                    }
                }
                Text("Compass checks while open. Optional background checks depend on iOS scheduling and device protection.").font(.caption)
                if alerts {
                    Toggle("Allow background spending checks",isOn:$background)
                }
                NavigationLink("Monthly history") { MonthlyBudget() }
                NavigationLink("Expense entry") { DailyBook(category:"Expense") }
            }
            spendingReview
            subscriptions
            forecast
        }.pageIdentity("VitalBudget").navigationTitle("Spending plan").scrollDismissesKeyboard(.interactively)
            .task(id:alertKey) { await notify() }
    }
    private func bar(_ name:String,_ used:Int,_ cap:Int) -> some View {
        VStack(alignment:.leading) {
            Text(name + " · " + Vital.usd(used))
            if cap > 0 {
                ProgressView(value:min(1,Double(used)/Double(cap)))
                Text(Vital.usd(abs(cap-used)) + (used > cap ? " over limit" : " remaining"))
            }
        }
    }
    private var spendingReview:some View {
        let rows = expenses.filter { $0.created >= Vital.start(30) && $0.created <= Date() && !Vital.clean($0.note).isEmpty }
        let groups = Dictionary(grouping:rows) { Vital.clean($0.note).lowercased() }
        let repeated = groups.keys.filter { (groups[$0]?.count ?? 0) >= 2 }
        return Section("Repeated purchases · 30 days") {
            Text("Review optional purchases. Saving estimates assume skipping one average purchase.").font(.caption)
            if repeated.isEmpty { Text("No repeated descriptions yet.") }
            ForEach(repeated.sorted(),id:\.self) { name in
                let matches = groups[name] ?? []
                let sum = matches.reduce(0) { $0 + $1.amount }
                DisclosureGroup(name + " · " + Vital.usd(sum)) {
                    Text("\(matches.count) purchases. One fewer could save " + Vital.usd(sum / max(matches.count,1)))
                    Button("Add review task") {
                        db.insert(CompassTask(title:"Review spending on " + name))
                        _ = Vital.save(db,status:&status)
                    }
                }
            }
            NavigationLink("Detect recurring charges") { FinanceReview() }
        }
    }
    private var subscriptions:some View {
        let active = bills.filter { !$0.paid && $0.category == "Subscription" }
        return Section("Monthly subscriptions") {
            TextField("Service",text:$subscription).guideField("Service",empty:subscription.isEmpty)
            VitalMoneyField("Monthly fee",$fee)
            DatePicker("Next charge",selection:$due,displayedComponents:.date)
            Button("Add recurring bill") {
                guard let cost = BudgetMonth.limitCents(fee), !Vital.clean(subscription).isEmpty else { status = "Enter the service and fee."; return }
                db.insert(CompassBill(title:Vital.clean(subscription),cents:cost,due:due,frequency:"monthly",category:"Subscription"))
                if Vital.save(db,status:&status) { subscription = ""; fee = "" }
            }
            ForEach(active) { bill in LabeledContent(bill.title,value:Vital.usd(bill.cents)) }
            LabeledContent("Annualized",value:Vital.usd(active.reduce(0) { $0 + $1.cents } * 12))
            NavigationLink("Manage bills and renewals") { BillDesk() }
        }
    }
    private var forecast:some View {
        let limit = Calendar.current.date(byAdding:.day,value:days,to:Date()) ?? Date()
        let pending = bills.filter { !$0.paid && $0.due <= limit }
        let total = pending.reduce(0) { $0 + estimated($1,through:limit) }
        return Section("Purchase check") {
            Picker("Outlook",selection:$days) { ForEach([7,30,90],id:\.self) { Text("\($0) days").tag($0) } }
            ForEach(pending) { item in
                LabeledContent(item.title + " · " + item.due.formatted(date:.abbreviated,time:.omitted),value:Vital.usd(estimated(item,through:limit)))
            }
            LabeledContent("Unpaid and projected bills",value:Vital.usd(total))
            VitalMoneyField("Cash available",$balance)
            VitalMoneyField("Keep in reserve",$buffer)
            VitalMoneyField("Purchase cost",$price)
            if let available = BudgetMonth.limitCents(balance), let hold = Vital.amount(buffer), let cost = Vital.amount(price) {
                let after = available - total - hold - cost
                LabeledContent(after >= 0 ? "Remaining after purchase" : "Shortfall",value:Vital.usd(abs(after)))
            }
            Text("Includes overdue balances and repeat dates. Excludes unrecorded costs and future income.").font(.footnote)
            NavigationLink("Cash flow projection") { CashPlanner() }
        }
    }
    private func estimated(_ bill:CompassBill,through limit:Date) -> Int {
        var amount = bill.cents, date = bill.due
        let today = Calendar.current.startOfDay(for:Date())
        if date < today {
            let cal = Calendar(identifier:.gregorian)
            if bill.frequency == "monthly", let start = cal.dateInterval(of:.month,for:today)?.start {
                date = cal.date(byAdding:.month,value:-1,to:start) ?? date
            } else if bill.frequency == "weekly" || bill.frequency == "biweekly" {
                let interval = bill.frequency == "weekly" ? 7 : 14
                let gap = cal.dateComponents([.day],from:cal.startOfDay(for:date),to:today).day ?? 0
                date = cal.date(byAdding:.day,value:max(0,(gap-1)/interval)*interval,to:date) ?? date
            }
        }
        for _ in 0..<16 {
            guard let next = bill.nextDue(after:date), next > date, next <= limit else { break }
            if next >= today { amount += bill.cents }
            date = next
        }
        return amount
    }
}

struct VitalGoals: View {
    @Environment(\.modelContext) private var db
    @Query(sort:\DailyRecord.created,order:.reverse) private var rows:[DailyRecord]
    @State private var title = ""
    @State private var cost = ""
    @State private var travel = ""
    @State private var nightly = ""
    @State private var food = ""
    @State private var nights = 2
    @State private var people = 2
    @State private var payer = true
    @State private var names = ""
    @State private var deadline = Date().addingTimeInterval(86400 * 30)
    @State private var status = ""
    @State private var contribution = ""
    @State private var selected:DailyRecord?
    private func create(_ category:String, _ name:String,_ amount:Int,_ tags:[String] = []) {
        let row = Vital.tagged(category,name,amount,tags)
        if Vital.save(db,[row],status:&status) { title = ""; cost = "" }
    }
    var body: some View {
        CompassForm("VitalGoals",["Plan", "Savings"]) {
            if !status.isEmpty { Text(status) }
            Section("Plan") {
                TextField("Goal, trip or shared purchase name",text:$title).guideField("Goal, trip or shared purchase name",empty:title.isEmpty)
                VitalMoneyField("Target or shared total",$cost)
                DatePicker("Savings deadline",selection:$deadline,in:Date.now...,displayedComponents:.date)
                Button("Save target") {
                    guard let amount = BudgetMonth.limitCents(cost), !Vital.clean(title).isEmpty else { status = "Enter a name and target."; return }
                    create("Savings target",title,amount,[String(deadline.timeIntervalSince1970),"0"])
                }
                Stepper("\(people) people including you",value:$people,in:2...30)
                Text("Estimates and settlements stay separate from your spending ledger.").font(.caption)
            }.id("Plan")
            trip
            splits
            Section("Savings") {
                ForEach(rows.filter { $0.category == "Savings target" }) { row in
                    if let tags = row.documentTags, tags.count == 2, let stamp = Double(tags[0]), stamp.isFinite,
                       let saved = Int(tags[1]), saved >= 0, saved <= row.amount, row.amount > 0 {
                        goal(row,date:Date(timeIntervalSince1970:stamp),saved:saved)
                    }
                }
            }.id("Savings")
        }.pageIdentity("VitalGoals").navigationTitle("Savings and splits").scrollDismissesKeyboard(.interactively)
    }
    private var trip:some View {
        Section("Trip estimate") {
            VitalMoneyField("Transport for everyone",$travel)
            VitalMoneyField("Lodging per night for everyone",$nightly)
            VitalMoneyField("Food per person each day",$food)
            Stepper("\(nights) nights",value:$nights,in:0...90)
            if let a = Vital.amount(travel), let b = Vital.amount(nightly), let c = Vital.amount(food) {
                let total = a + nights*b + (nights+1)*people*c
                LabeledContent("Group total",value:Vital.usd(total))
                LabeledContent("Each, rounded up",value:Vital.usd((total+people-1)/people))
                Button("Save trip estimate") {
                    create("Trip estimate",title + " · \(people) people · \(nights) nights · " + Vital.usd(total),total)
                }.disabled(total <= 0 || total > 1_000_000_000 || Vital.clean(title).isEmpty)
            } else { Text("Check the dollar amounts.") }
            ForEach(rows.filter { $0.category == "Trip estimate" }) { row in Text(row.note) }
        }
    }
    private var splits:some View {
        Section("Split equally") {
            Toggle("I paid the full bill",isOn:$payer)
            TextField(payer ? "Other names, comma separated" : "Who paid?",text:$names)
            if let total = BudgetMonth.limitCents(cost) {
                let mine = (total+people-1)/people
                Text("My share · " + Vital.usd(mine) + ". Extra cents go to the first shares, starting with yours.")
                Button("Record outstanding shares") {
                    let list = names.components(separatedBy:",").map(Vital.clean)
                    guard list.count == (payer ? people-1 : 1), !list.contains(""), !Vital.clean(title).isEmpty else {
                        status = "Enter the purchase name and \(payer ? people-1 : 1) other names."; return
                    }
                    let shares = list.enumerated().compactMap { i,name -> DailyRecord? in
                        let value = payer ? total/people + (i+1 < total%people ? 1 : 0) : mine
                        return value > 0 ? DailyRecord(payer ? "Owed to me" : "I owe",name + " · " + title,value) : nil
                    }
                    if Vital.save(db,shares,status:&status) { names = ""; cost = "" }
                }
            }
            ForEach(rows.filter { $0.category == "Owed to me" || $0.category == "I owe" }) { row in
                DisclosureGroup(row.category + " · " + row.note + " · " + Vital.usd(row.amount)) {
                    Button("Mark settled") { row.category = "Settled share"; _ = Vital.save(db,status:&status) }
                }
            }
        }
    }
    private func goal(_ row:DailyRecord,date:Date,saved:Int) -> some View {
        let left = row.amount-saved
        let days = max(1,Calendar.current.dateComponents([.day],from:Date(),to:date).day ?? 1)
        return VStack(alignment:.leading) {
            ProgressView(row.note,value:Double(saved),total:Double(row.amount))
            Text(Vital.usd(saved) + " of " + Vital.usd(row.amount))
            Text(left == 0 ? "Reached" : "By " + date.formatted(date:.abbreviated,time:.omitted) + " · " + Vital.usd((left+days-1)/days) + " per day")
            if selected == row {
                VitalMoneyField("Deposit",$contribution)
                Button("Record savings") {
                    guard let value = BudgetMonth.limitCents(contribution), value <= left else { status = "Check the deposit and remaining amount."; return }
                    row.documentTags = [String(date.timeIntervalSince1970),String(saved+value)]
                    if Vital.save(db,status:&status) { selected = nil }
                }
            } else if left > 0 {
                Button("Add contribution") { selected = row; contribution = "" }
            }
        }
    }
}

@MainActor enum VitalAlerts {
    static var background:Bool {
        UserDefaults.standard.bool(forKey:"vital.alerts") && UserDefaults.standard.bool(forKey:"vital.background")
    }
    static func key(_ expenses:[DailyRecord],weekly:Int,monthly:Int) -> String {
        let cal = Calendar.current
        var hits = [String]()
        for (period,cap) in [(Calendar.Component.weekOfYear,weekly),(.month,monthly)] where cap > 0 {
            guard let start = cal.dateInterval(of:period,for:.now)?.start else { continue }
            let spent = expenses.lazy.filter { $0.created >= start && $0.created <= Date.now }.reduce(Decimal.zero) { $0 + Decimal($1.amount) }
            if spent * 10 >= Decimal(cap) * 9 { hits.append("\(period)-\(DailyHabit.key(start))-\(cap)") }
        }
        return hits.joined(separator:"/")
    }
    private static var checking = false
    static func check(_ container:ModelContainer) async throws {
        let prefs = UserDefaults.standard
        guard !checking, prefs.bool(forKey:"vital.alerts"), !Task.isCancelled else { return }
        checking = true
        defer { checking = false }
        let db = ModelContext(container)
        let start = Vital.start(32)
        let query = FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Expense" && $0.created >= start })
        let value = key(try db.fetch(query),weekly:prefs.integer(forKey:"vital.week"),monthly:prefs.integer(forKey:"compass.monthlyBudgetCents"))
        guard !value.isEmpty, prefs.string(forKey:"vital.warned") != value else { return }
        let center = UNUserNotificationCenter.current()
        let notice = UNMutableNotificationContent()
        notice.title = "Compass"
        notice.body = "Recorded spending has reached 90% of a budget. Review your spending plan."
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval:5,repeats:false)
        try await center.add(UNNotificationRequest(identifier:"vital.budget",content:notice,trigger:trigger))
        if prefs.bool(forKey:"vital.alerts") { prefs.set(value,forKey:"vital.warned") }
        else { center.removePendingNotificationRequests(withIdentifiers:["vital.budget"]) }
    }
}
