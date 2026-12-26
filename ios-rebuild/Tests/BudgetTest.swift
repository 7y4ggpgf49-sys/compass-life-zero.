import Foundation

@main
struct BudgetTest {
    static func main() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: -18_000)!
        let now = calendar.date(from: DateComponents(year: 2026, month: 1, day: 2))!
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
