import Foundation

@main
struct BudgetTest {
    static func main() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: -18_000)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 1, day: 2))!
        let account = UUID()
        func sample(_ kind:String,_ n:Int,_ days:Double = 0) -> BalancePoint {
            BalancePoint(id:UUID(),account:account,name:"Test",kind:kind,category:"",cents:n,basis:10000,rate:0,payment:500,due:now,date:now.addingTimeInterval(days*86400))
        }
        let debt = sample("Debt",2000)
        precondition(debt.months == 4 && sample("Savings",2500).months == 15)
        precondition(BalancePoint.net([debt,sample("Debt",1500,1)]) == -1500)
        precondition(BalancePoint.net([sample("Asset",1234)]) == 1234)
        precondition(BalancePoint.net([sample("Savings",2500)]) == 0)
        let encoded = try JSONEncoder().encode(debt)
        let restored = try JSONDecoder().decode(BalancePoint.self,from:encoded)
        precondition(restored.account == account && restored.cents == 2000)
        let csv = LedgerEntry(day:now,description:"  Coffee  Shop ",cents:-500)
        precondition(csv.matchKey == LedgerEntry(day:now,description:"coffee shop",cents:-500))
        precondition(csv.matchKey != LedgerEntry(day:now,description:"coffee shop",cents:500))
        let rows = try LedgerEntry.parse(Data("""
        Date,Description,Amount
        2025-07-31,Old,-100
        2025-12-31,Food,-12.50
        2026-01-01,Pay,100.01
        2026-01-02,Rent,-90.50
        2026-01-03,Future,-5
        """.utf8), calendar: calendar)
        let months = BudgetMonth.trend(rows, through: now, calendar: calendar)
        precondition(months.count == 6 && months[0].count == 0)
        precondition(months[4].spending == 1250 && months[5].spending == 9050)
        precondition(months[5].income == 10001 && months[5].count == 2)
        precondition(BudgetMonth.limitCents("0,01") == 1)
        precondition(BudgetMonth.limitCents("10000000") == 1_000_000_000)
        for invalid in ["", "-1", "0", "0.001", "1,000", "10000000.01"] {
            precondition(BudgetMonth.limitCents(invalid) == nil)
        }
    }
}
