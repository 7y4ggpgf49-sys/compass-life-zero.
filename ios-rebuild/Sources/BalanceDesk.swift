import SwiftUI
import SwiftData
import Charts

struct BalanceDesk:View {
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Balance history" },sort:\DailyRecord.created,order:.reverse) private var rows:[DailyRecord]
    @Environment(\.modelContext) private var db
    @State private var kind = "Asset"
    @State private var name = ""
    @State private var category = ""
    @State private var amount = ""
    @State private var basis = ""
    @State private var rate = ""
    @State private var payment = ""
    @State private var due = Date()
    @State private var change = ""
    @State private var selected:UUID?
    @State private var status = ""
    private var points:[BalancePoint] {
        rows.compactMap { try? JSONDecoder().decode(BalancePoint.self,from:Data($0.note.utf8)) }
    }
    private func usd(_ cents:Decimal) -> String { (cents/100).formatted(.currency(code:"USD")) }
    private func field(_ title:String,_ value:Binding<String>) -> some View {
        TextField(title,text:value).keyboardType(.decimalPad)
    }
    var body:some View {
        let history = points
        let latest = BalancePoint.latest(history)
        List {
            Section("Tracked net worth") {
                if latest.isEmpty { Text("Add an asset or debt to start tracking.") }
                else { Text(usd(BalancePoint.net(latest))).font(.title.bold()) }
                Text("Assets less debt. Savings goals and separate manual snapshots are excluded to avoid counting balances twice.").font(.caption)
                if history.count != rows.count { Text("Some entries could not be read. Totals may be incomplete.").foregroundStyle(.red) }
                NavigationLink("Cash flow and spending") { CashFlowHistory() }
                if !status.isEmpty { Text(status) }
            }
            ForEach(latest) { point in
                Section {
                    Button { selected = selected == point.account ? nil : point.account; change = "" } label: {
                        LabeledContent(point.name,value:usd(Decimal(point.cents)))
                    }
                    Text(point.kind + " • " + point.category).font(.caption)
                    if selected == point.account { detail(point,history.filter { $0.account == point.account }) }
                }
            }
            Section("New record • USD") {
                Picker("Record",selection:$kind) { ForEach(["Asset","Debt","Savings"],id:\.self) { Text($0) } }.pickerStyle(.segmented)
                TextField("Account or goal name",text:$name)
                TextField("Category",text:$category)
                field("Current balance", $amount)
                if kind != "Debt" { field(kind == "Asset" ? "Purchase value" : "Target", $basis) }
                if kind == "Debt" { field("APR %", $rate) }
                if kind != "Asset" {
                    field(kind == "Debt" ? "Monthly minimum" : "Planned monthly contribution",$payment)
                    DatePicker(kind == "Debt" ? "Payment due" : "Target date",selection:$due,displayedComponents:.date)
                }
                Button("Save "+kind.lowercased()) { create(latest) }
                if !status.isEmpty { Text(status) }
            }
        }.navigationTitle("Balances and savings")
        .scrollDismissesKeyboard(.interactively)
        .toolbar { ToolbarItemGroup(placement:.keyboard) { Spacer(); Button("Done") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil) } } }
    }
    @ViewBuilder private func detail(_ p:BalancePoint,_ history:[BalancePoint]) -> some View {
        if p.kind == "Asset" { LabeledContent("Purchase value",value:usd(Decimal(p.basis))) }
        else {
            if p.kind == "Savings" {
                ProgressView(value:min(Double(p.cents),Double(p.basis)),total:max(1,Double(p.basis))) { Text("Target "+usd(Decimal(p.basis))) }
            } else { LabeledContent("APR",value:p.rate.formatted()+"%") }
            LabeledContent(p.kind == "Debt" ? "Due" : "Target date",value:p.due.formatted(date:.abbreviated,time:.omitted))
            LabeledContent("Monthly plan",value:usd(Decimal(p.payment)))
            if let n = p.months, let date = Calendar.current.date(byAdding:.month,value:n,to:p.date) {
                Text(n == 0 ? "Target reached" : "Estimated finish "+date.formatted(date:.abbreviated,time:.omitted))
            } else { Text("No payoff within 100 years at this payment.") }
            Text("Estimate from the last balance at fixed monthly payments and APR. Entries record principal reductions or contributions only. No money moves.").font(.caption)
        }
        field(p.kind == "Asset" ? "Updated value" : p.kind == "Debt" ? "Principal paid" : "Contribution",$change)
        Button("Record change") { update(p) }
        if history.count > 1 {
            Chart(history) { row in
                LineMark(x:.value("Date",row.date),y:.value("USD",Double(row.cents)/100))
            }.frame(height:150)
        }
        ForEach(history) { item in
            LabeledContent(item.date.formatted(),value:usd(Decimal(item.cents)))
        }
    }
    private func cents(_ value:String) -> Int? { ["0","0.00","0.0"].contains(value) ? 0 : BudgetMonth.limitCents(value) }
    private func create(_ items:[BalancePoint]) {
        let label = name.trimmingCharacters(in:.whitespacesAndNewlines)
        let interest = kind == "Debt" ? Double(rate.replacingOccurrences(of:",",with:".")) : 0
        guard !label.isEmpty,label.count <= 100,category.count <= 100,
              !items.contains(where:{ $0.kind == kind && $0.name.localizedCaseInsensitiveCompare(label) == .orderedSame }),
              let value = cents(amount),let apr = interest,(0...100).contains(apr),
              let cost = kind == "Debt" ? 0 : cents(basis),kind != "Savings" || cost > 0,
              let monthly = kind == "Asset" ? 0 : BudgetMonth.limitCents(payment) else {
            status = "Use a unique name, a balance, and valid values for the displayed fields."; return
        }
        let point = BalancePoint(id:UUID(),account:UUID(),name:label,kind:kind,category:category,cents:value,basis:cost,rate:apr,payment:monthly,due:due,date:Date())
        if save(point,after:nil) { name = ""; amount = ""; category = ""; basis = ""; rate = ""; payment = "" }
    }
    private func update(_ p:BalancePoint) {
        guard let delta = cents(change),p.kind == "Asset" || delta > 0 else { status = "Check the amount."; return }
        let value = p.kind == "Asset" ? delta : p.cents + (p.kind == "Debt" ? -delta : delta)
        guard (0...1_000_000_000).contains(value) else { status = "Amount outside the supported balance range."; return }
        if save(BalancePoint(id:UUID(),account:p.account,name:p.name,kind:p.kind,category:p.category,cents:value,basis:p.basis,rate:p.rate,payment:p.payment,due:p.due,date:Date()),after:p.id) { change = "" }
    }
    private func save(_ p:BalancePoint,after prior:UUID?) -> Bool {
        do {
            let transaction = ModelContext(db.container)
            let rows = try transaction.fetch(FetchDescriptor<DailyRecord>(predicate:#Predicate { $0.category == "Balance history" }))
            let latest = try BalancePoint.latest(rows.map { try JSONDecoder().decode(BalancePoint.self,from:Data($0.note.utf8)) })
            guard latest.first(where:{ $0.account == p.account })?.id == prior else { status = "Balance changed. Review again."; return false }
            let text = String(decoding:try JSONEncoder().encode(p),as:UTF8.self)
            transaction.insert(DailyRecord("Balance history",text,p.cents))
            try transaction.save()
            selected = p.account
            status = "Balance saved."
            return true
        } catch { status = "Unable to save. Check Storage integrity."; return false }
    }
}

struct CashFlowHistory:View {
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Income" || $0.category == "Expense" },sort:\DailyRecord.created) private var rows:[DailyRecord]
    @State private var period = "Month"
    @State private var day = Date()
    @State private var selection:Date?
    var body:some View {
        let cal = Calendar.current
        let span:Calendar.Component = period == "Day" ? .day : period == "Week" ? .weekOfYear : period == "Month" ? .month : .year
        let unit:Calendar.Component = period == "Day" ? .hour : period == "Year" ? .month : .day
        let records = rows.filter { cal.isDate($0.created,equalTo:day,toGranularity:span) }
        let selected = records.filter { item in selection.map { cal.isDate(item.created,equalTo:$0,toGranularity:unit) } ?? true }
        List {
            Picker("Period",selection:$period) { ForEach(["Day","Week","Month","Year"],id:\.self) { Text($0) } }.pickerStyle(.segmented)
            DatePicker("Period containing",selection:$day,displayedComponents:.date)
            if records.isEmpty { Text("No transactions in this period.") }
            else {
                Chart(records) { row in
                    BarMark(x:.value("When",row.created,unit:unit),y:.value("USD",Double(row.amount)/100))
                        .foregroundStyle(by:.value("Type",row.category)).position(by:.value("Type",row.category))
                }.frame(height:220).chartXSelection(value:$selection)
                if let selection { Button("Clear selection • "+selection.formatted()) { self.selection = nil } }
                ForEach(["Income","Expense"],id:\.self) { kind in
                    let sum = selected.filter { $0.category == kind }.reduce(Decimal.zero) { $0+Decimal($1.amount) }
                    LabeledContent(kind,value:(sum/100).formatted(.currency(code:"USD")))
                }
                ForEach(selected) { row in LabeledContent(row.note,value:(Decimal(row.amount)/100).formatted(.currency(code:"USD"))) }
            }
        }.onChange(of:period) { _,_ in selection = nil }.onChange(of:day) { _,_ in selection = nil }
        .navigationTitle("Cash flow")
    }
}
