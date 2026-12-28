import Foundation

@main enum BankTest {
    static func main() {
        let parser = BankLine.parser()
        func make(_ amount:Decimal, currency:String? = "USD", date:String = "2024-02-29",
                  host:String = "https://example.org", pending:Bool? = false) -> BankLine? {
            BankLine(origin:host,remoteID:"test-id",date:date,name:"Example",amount:amount,currency:currency,pending:pending,parser:parser)
        }
        let charge = make(Decimal(423)/100)
        precondition(charge?.entry.cents == -423 && charge?.label == "Expense")
        precondition(make(-53)?.entry.cents == 5300 && make(-53)?.label == "Income")
        precondition(make(0) == nil && make(Decimal(1)/1000) == nil)
        precondition(make(1,currency:nil) == nil && make(1,currency:"EUR") == nil)
        precondition(make(2,date:"2025-02-29") == nil)
        precondition(make(3,pending:nil) == nil && make(3,pending:true)?.pending == true)
        precondition(make(4)?.id == charge?.id)
        precondition(make(4,host:"https://example.com")?.id != charge?.id)
        precondition(make(10_000_001) == nil)
    }
}
