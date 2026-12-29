import SwiftUI
import SwiftData

struct DailyDashboard:View {
    let money:Bool
    let health:Bool
    let healthFirst:Bool
    @Query private var records:[DailyRecord]
    init(money:Bool,health:Bool,healthFirst:Bool) {
        self.money = money
        self.health = health
        self.healthFirst = healthFirst
        let start = Calendar.current.startOfDay(for:.now)
        let end = Calendar.current.date(byAdding:.day,value:1,to:start) ?? start
        _records = Query(filter:#Predicate<DailyRecord> { $0.created >= start && $0.created < end })
    }
    private func summary(_ category:String,_ unit:String) -> String {
        let rows = records.filter { $0.category == category }
        guard !rows.isEmpty else { return "Not logged" }
        let total = rows.reduce(Decimal.zero) { $0 + Decimal($1.amount) }
        return unit == "USD" ? (total/100).formatted(.currency(code:"USD")) : total.formatted()+" "+unit
    }
    private var wellness:some View {
        NavigationLink { VitalityDesk() } label: {
            VStack(alignment:.leading) {
                Label("Health today",systemImage:"heart").font(.headline)
                LabeledContent("Water",value:summary("Water (oz)","oz"))
                LabeledContent("Protein",value:summary("Protein (g)","g"))
                LabeledContent("Sleep",value:summary("Sleep (min)","min"))
            }.padding().compassCard().fridayLens()
        }.buttonStyle(.plain)
    }
    var body:some View {
        if health && healthFirst { wellness }
        if money {
            NavigationLink { NativeFinanceScreen() } label: {
                VStack(alignment:.leading) {
                    Label("Cash flow today",systemImage:"banknote").font(.headline)
                    LabeledContent("Income",value:summary("Income","USD"))
                    LabeledContent("Expenses",value:summary("Expense","USD"))
                }.padding().compassCard().fridayLens()
            }.buttonStyle(.plain)
        }
        if health && !healthFirst { wellness }
    }
}
