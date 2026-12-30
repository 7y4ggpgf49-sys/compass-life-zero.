import SwiftData
import SwiftUI

@Model final class CompassBill {
    var id: String
    var title: String
    var cents: Int
    var due: Date
    var frequency: String
    var anchor: Int
    var category: String
    var paid: Bool
    var paidDate: Date?
    var actualPaid: Int?

    init(id: String = UUID().uuidString, title: String, cents: Int, due: Date,
         frequency: String = "once", anchor: Int? = nil, category: String = "Bills & utilities",
         paid: Bool = false, paidDate: Date? = nil, actualPaid: Int? = nil) {
        self.id = id
        self.title = title
        self.cents = cents
        self.due = due
        self.frequency = frequency
        self.anchor = anchor ?? Calendar(identifier: .gregorian).component(.day, from: due)
        self.category = category
        self.paid = paid
        self.paidDate = paidDate
        self.actualPaid = actualPaid
    }

    func nextDue(after date: Date) -> Date? {
        let calendar = Calendar(identifier: .gregorian)
        switch frequency {
        case "weekly", "biweekly":
            return calendar.date(byAdding: .day, value: frequency == "weekly" ? 7 : 14, to: date)
        case "monthly":
            // Preserve the original day through shorter months (Jan 31 → Feb 28 → Mar 31).
            guard let next = calendar.dateInterval(of: .month, for: date)?.end,
                  let days = calendar.range(of: .day, in: .month, for: next) else { return nil }
            return calendar.date(byAdding: .day, value: min(max(1, anchor), days.count) - 1, to: next)
        default: return nil
        }
    }
}

private func billUSD(_ cents: Int) -> String {
    (Decimal(cents) / 100).formatted(.currency(code: "USD"))
}

struct BillDesk: View {
    @Environment(\.modelContext) private var db
    @Query(sort: \CompassBill.due) private var bills: [CompassBill]
    @State private var adding = false
    @State private var removing: CompassBill?
    @State private var message = ""
    @AppStorage("bills.window") private var horizon = 0
    private var visibleBills:[CompassBill] {
        let start = Calendar.current.startOfDay(for:Date())
        let end = Calendar.current.date(byAdding:.day,value:max(0,horizon),to:start) ?? start
        return open.filter { horizon == 0 || $0.due < end }
    }
    private var open: [CompassBill] { bills.filter { !$0.paid } }

    var body: some View {
        CompassList {
            NavigationLink("Explore bill outlook") { BillOutlook() }
            Section("Outstanding bills") {
                LabeledContent("Open total", value: billUSD(open.reduce(0) { $0 + $1.cents }))
                Text("Recording a payment never transfers money. Recurring bills advance one period when marked paid.")
                    .font(.footnote)
                if !message.isEmpty { Text(message).foregroundStyle(.red) }
                NavigationLink("Manage bill alerts") { NativeAlerts() }
                Button("Add a bill") { adding = true }
            }
            Picker("Due before",selection:$horizon) {
                Text("All").tag(0)
                Text("Overdue").tag(-1)
                Text("7 days").tag(7)
                Text("30 days").tag(30)
            }.pickerStyle(.segmented)
            if horizon != 0 {
                LabeledContent("In this window",value:billUSD(visibleBills.reduce(0){$0+$1.cents}))
            }
            if visibleBills.isEmpty { Text("No outstanding bills in this window.").foregroundStyle(.secondary) }
            ForEach(visibleBills) { bill in
                Section(bill.title) {
                    LabeledContent(bill.category, value: billUSD(bill.cents)).fridayLens()
                    Text(bill.due.formatted(date: .long, time: .omitted) + " · " + bill.frequency)
                        .foregroundStyle(bill.due < Calendar.current.startOfDay(for: Date()) ? Color.orange : Color.primary).fridayLens(.deadline)
                    NavigationLink("Record payment") { BillForm(bill: bill, paying: true) }
                    NavigationLink("Edit bill") { BillForm(bill: bill) }
                    Button("Remove bill", role: .destructive) { removing = bill }
                }
            }
            Section("Payment history") {
                ForEach(bills.filter(\.paid).sorted { ($0.paidDate ?? $0.due) > ($1.paidDate ?? $1.due) }) { bill in
                    VStack(alignment: .leading) {
                        LabeledContent(bill.title, value: billUSD(bill.actualPaid ?? bill.cents))
                        if let date = bill.paidDate { Text(date.formatted(date: .long, time: .omitted)).font(.caption) }
                        if bill.actualPaid == nil { Text("Scheduled amount shown").font(.caption) }
                    }
                }
            }
        }
        .pageIdentity("BillDesk").navigationTitle("Bills")
        .orbitSheet(isPresented: $adding) { NavigationStack { BillForm() } }
        .alert("Remove this bill and stop its recurrence?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { bill in
            Button("Remove", role: .destructive) {
                guard !bill.paid else { return }
                db.delete(bill)
                do { try db.save() } catch { db.rollback(); message = error.localizedDescription }
            }
            Button("Cancel", role: .cancel) {}
        }
    }
}

private struct BillForm: View {
    var bill: CompassBill? = nil
    var paying = false
    @Environment(\.modelContext) private var db
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var amount = ""
    @State private var date = Date()
    @State private var category = "Bills & utilities"
    @State private var frequency = "once"
    @State private var recordExpense = true
    @State private var error = ""

    var body: some View {
        CompassForm {
            VStack(alignment:.leading,spacing:8) {
                Label(paying ? "Payment review" : "Scheduled amount",systemImage:paying ? "checkmark.seal" : "calendar")
                Text(amount.isEmpty ? "—" : amount).font(.largeTitle.bold()).monospacedDigit()
                Text(date.formatted(date:.long,time:.omitted) + " · " + frequency.capitalized)
            }.padding().compassCard().fridayLens(.deadline)
            if paying { Text(title).font(.headline) }
            else {
                if bill == nil { LifeFill(field:"bill",target:$title,date:$date,amount:$amount,frequency:$frequency) }
                TextField("Bill name", text: $title).guideField("Bill name",empty:title.isEmpty)
                TextField("Category", text: $category).guideField("Category",empty:category.isEmpty)
                Picker("Frequency", selection: $frequency) {
                    ForEach(["once", "weekly", "biweekly", "monthly"], id: \.self) { rule in
                        Text(rule.capitalized).tag(rule)
                    }
                }
            }
            TextField(paying ? "Actual payment in USD" : "Amount in USD", text: $amount).keyboardType(.decimalPad)
            if paying {
                DatePicker("Paid on", selection: $date, in: ...Date.now, displayedComponents: .date)
                Toggle("Add expense to daily log", isOn: $recordExpense)
                Text("Turn off if already recorded. This records a payment you made outside Compass.").font(.caption)
            } else {
                DatePicker("Due", selection: $date, displayedComponents: .date)
            }
            if !error.isEmpty { Text(error).foregroundStyle(.red) }
            Button(paying ? "Mark paid" : "Save bill") { save() }
        }
        .modifier(RememberEntry(key:"new-bill",active:bill == nil && !paying,value:Binding(get:{
            SavedEntry(name:title,details:amount,date:date,category:category,frequency:frequency)
        },set:{ draft in
            title = draft.name
            amount = draft.details
            date = draft.date ?? date
            category = draft.category ?? category
            frequency = draft.frequency ?? frequency
        })))
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement:.keyboard) {
                Spacer()
                Button("Done") { UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder),to:nil,from:nil,for:nil) }
            }
        }
        .pageIdentity("BillForm").navigationTitle(paying ? "Payment" : "Bill details")
        .onAppear {
            guard let bill else { return }
            title = bill.title
            amount = NSDecimalNumber(decimal: Decimal(bill.cents) / 100).stringValue
            if !paying { date = bill.due }
            category = bill.category
            frequency = bill.frequency
        }
    }

    private func save() {
        let name = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let number = amount.replacingOccurrences(of: ",", with: ".")
        guard !name.isEmpty, name.count <= 160, !category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              number.range(of: #"^[0-9]{1,8}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
              let value = Decimal(string: number, locale: Locale(identifier: "en_US_POSIX")),
              value > 0, value <= 10_000_000 else {
            error = "Enter a name, category and positive USD amount up to 10 million, with at most two decimal places."
            return
        }
        let cents = NSDecimalNumber(decimal: value * 100).intValue
        let calendar = Calendar(identifier: .gregorian)
        let day = calendar.startOfDay(for: date)
        if let bill {
            guard !bill.paid else { error = "Payment already recorded."; return }
            if paying {
                guard day <= Date() else { error = "Choose today or earlier."; return }
                if bill.frequency != "once" {
                    guard let next = bill.nextDue(after: bill.due) else { error = "Check the recurrence before paying."; return }
                    db.insert(CompassBill(title: bill.title, cents: bill.cents, due: next, frequency: bill.frequency,
                                          anchor: bill.anchor, category: bill.category))
                }
                if recordExpense {
                    let entry = DailyRecord("Expense", bill.title + " · " + bill.category, cents)
                    entry.created = day
                    db.insert(entry)
                }
                bill.paid = true
                bill.actualPaid = cents
                bill.paidDate = day
            } else {
                if !calendar.isDate(day, inSameDayAs: bill.due) || frequency != bill.frequency {
                    bill.anchor = calendar.component(.day, from: day)
                }
                bill.title = name
                bill.cents = cents
                bill.due = day
                bill.frequency = frequency
                bill.category = category
            }
        } else {
            db.insert(CompassBill(title: name, cents: cents, due: day, frequency: frequency, category: category))
        }
        do { try db.save(); title = ""; amount = ""; dismiss() }
        catch { db.rollback(); self.error = error.localizedDescription }
    }
}
