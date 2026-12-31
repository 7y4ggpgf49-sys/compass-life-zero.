import SwiftUI
import SwiftData

struct CashOutlook:View {
    @Query(filter:#Predicate<DailyRecord> { $0.category == "Expense" || $0.category == "Income" || $0.category == "Savings target" }) private var records:[DailyRecord]
    @Query private var bills:[CompassBill]
    @AppStorage("cash.outlook.days") private var days = 90
    @AppStorage("cash.outlook.cut") private var cut = 0
    @State private var incomeChange = ""
    @State private var expenseChange = ""
    @State private var upfront = ""
    @State private var hours = 0
    private func amount(_ text:String) -> Decimal? {
        let trimmed = text.trimmingCharacters(in:.whitespacesAndNewlines)
        if trimmed.isEmpty { return 0 }
        let normalized = trimmed.replacingOccurrences(of:Locale.current.decimalSeparator ?? ".",with:".")
        guard normalized.range(of:#"^-?[0-9]{1,8}(\.[0-9]{1,2})?$"#,options:.regularExpression) != nil else { return nil }
        return Decimal(string:normalized,locale:Locale(identifier:"en_US_POSIX"))
    }
    @State private var reserve = ""
    @Environment(\.calendar) private var cal
    private func money(_ cents:Decimal) -> String { (cents/100).formatted(.currency(code:"USD")) }
    private func samples(_ now:Date) -> [CashProjection.Sample] {
        let paid = Set(bills.filter(\.paid).map { $0.title+" · "+$0.category })
        return (1...3).compactMap { index in
            guard let day = cal.date(byAdding:.month,value:-index,to:now),
                  let month = cal.dateInterval(of:.month,for:day) else { return nil }
            var result = CashProjection.Sample()
            for log in records where log.created >= month.start && log.created < month.end {
                if log.category == "Income" { result.income += Decimal(log.amount) }
                if log.category == "Expense" && !paid.contains(log.note) { result.spending += Decimal(log.amount) }
            }
            return result
        }
    }
    private func obligations(_ now:Date) -> Decimal {
        guard let end = cal.date(byAdding:.day,value:days,to:cal.startOfDay(for:now)) else { return 0 }
        var total = Decimal.zero
        for bill in bills where !bill.paid {
            var date = bill.due
            while date < end {
                total += Decimal(bill.cents)
                guard let next = bill.nextDue(after:date),next > date else { break }
                date = next
            }
        }
        return total
    }
    var body:some View {
        let now = Date()
        let totals = samples(now)
        let due = obligations(now)
        let buffer = amount(reserve)
        CompassForm("CashOutlook",["Model a change", "Assumptions"]) {
            Section("Model a change") {
                Picker("Days",selection:$days) {
                    ForEach([30,60,90,180],id:\.self) { Text("\($0)").tag($0) }
                }.pickerStyle(.segmented)
                Stepper("Reduce non-bill expenses by \(cut)%",value:$cut,in:0...40,step:5)
                TextField("Reserve from new income (USD)",text:$reserve).guideField("Reserve from new income (USD)",empty:reserve.isEmpty).keyboardType(.decimalPad)
                TextField("Monthly take-home change (USD)",text:$incomeChange).guideField("Monthly take-home change (USD)",empty:incomeChange.isEmpty).keyboardType(.numbersAndPunctuation)
                TextField("Monthly cost change (USD)",text:$expenseChange).guideField("Monthly cost change (USD)",empty:expenseChange.isEmpty).keyboardType(.numbersAndPunctuation)
                TextField("One-time cost (USD)",text:$upfront).guideField("One-time cost (USD)",empty:upfront.isEmpty).keyboardType(.decimalPad)
                Stepper("Extra hours per week • "+String(hours),value:$hours,in:0...168)
                Text("Try a job, course or move. Use negative changes for reductions. Blank means no change. Estimates exclude unentered taxes and lost benefits.").font(.caption)
                LabeledContent("Unpaid bills with repeats",value:money(due))
            }.id("Model a change")
            if let buffer,let income = amount(incomeChange),let cost = amount(expenseChange),let once = amount(upfront),
               let comparison = CashProjection.compare(totals,days:days,bills:due,reserve:buffer*100,cut:cut,monthlyIncome:income*100,monthlyCost:cost*100,upfront:once*100,hoursPerWeek:hours) {
                let result = comparison.changed
                Section("Estimated impact over "+String(days)+" days") {
                    LabeledContent("Keep current pattern",value:money(comparison.baseline.typical))
                    LabeledContent("With proposed changes",value:money(result.typical))
                    LabeledContent("Difference",value:money(comparison.difference))
                    if let hourly = comparison.hourlyBenefit {
                        LabeledContent("Net change per extra hour",value:money(hourly))
                    }
                    if result.guarded < buffer*100 {
                        Text("The lower estimate misses your reserve by "+money(buffer*100-result.guarded)+".")
                    }
                    Button("Reset assumptions") { incomeChange = "";expenseChange = "";upfront = "";hours = 0;cut = 0;reserve = "" }
                }
                Section("Projected change in cash") {
                    let values = [result.guarded,result.typical,result.strong]
                    let scale = max(1,values.map { abs(NSDecimalNumber(decimal:$0).doubleValue) }.max() ?? 1)
                    HStack(alignment:.center,spacing:12) {
                        ForEach(values.indices,id:\.self) { index in
                            let value = NSDecimalNumber(decimal:values[index]).doubleValue
                            VStack {
                                Text(["Lower","Median","Higher"][index]).font(.caption)
                                GeometryReader { box in
                                    let half = box.size.height/2
                                    let height = half * CGFloat(abs(value)/scale)
                                    Rectangle().fill(.secondary).frame(height:1).offset(y:half)
                                    RoundedRectangle(cornerRadius:4).fill(value < 0 ? Color.orange : Color.teal)
                                        .frame(height:height).offset(y:value < 0 ? half : half-height)
                                }.frame(height:100)
                                Text(money(values[index])).font(.caption2).monospacedDigit()
                            }
                        }
                    }.accessibilityHidden(true).fridayLens()
                    LabeledContent("Lower income, higher costs",value:money(result.guarded))
                    LabeledContent("Median month",value:money(result.typical))
                    LabeledContent("Higher income, lower costs",value:money(result.strong))
                    LabeledContent("Weekly savings room after reserve",value:money(result.weeklyRoom))
                    if result.guarded < 0 {
                        Text("The lower scenario falls short by " + money(-result.guarded) + ". Review bill dates before setting money aside.")
                    }
                }
                Section("Compare one goal at a time") {
                    ForEach(records.filter { $0.category == "Savings target" }) { goal in
                        if let tags = goal.documentTags,tags.count == 2,let stamp = Double(tags[0]),stamp.isFinite,
                           let saved = Int(tags[1]),saved >= 0,saved < goal.amount {
                            let time = Date(timeIntervalSince1970:stamp).timeIntervalSince(now)
                            let weekly = Decimal(goal.amount-saved) / Decimal(max(1,time/604800))
                            LabeledContent(goal.note,value:time <= 0 ? "Past due" : money(weekly)+" / week")
                            if time > 0 && weekly > result.weeklyRoom {
                                Text("Exceeds the conservative weekly estimate by " + money(weekly-result.weeklyRoom)).font(.caption)
                            }
                        }
                    }
                }
            } else {
                Text("Check amounts and use at most two decimal places. Reserve, one-time cost and adjusted monthly totals must be nonnegative. Record activity in each of the last three complete months.")
            }
            Section("Assumptions") {
                Text("Uses the last three complete months of Daily log, scaled to your chosen period. Excludes expenses matching a paid bill’s name and category. Includes overdue bills and scheduled repeats. Unmatched payments can count twice. Check estimates against complete records. No transfers are made.")
                NavigationLink("Review bills") { BillDesk() }
            }.id("Assumptions")
        }.pageIdentity("CashOutlook").navigationTitle("Cash outlook").scrollDismissesKeyboard(.interactively)
    }
}
