import Foundation

@main enum LedgerTest {
    static func main() throws {
        func read(_ rows: String) throws -> [LedgerEntry] {
            try LedgerEntry.parse(Data(("Date,Description,Amount\r\n" + rows).utf8))
        }
        let rows = try read("2024-02-29,\"Cafe, downtown\",-2.03\r\n2024-03-01,Pay,1000.1")
        precondition(rows.map(\.cents) == [-203, 100010] && rows[0].description == "Cafe, downtown")
        let bank = try LedgerEntry.parse(Data("""
        Transaction Date,Description,Type,Amount,Running Balance
        04/21/2026,"Store ""A"", CA",Purchase,"-$1,240.51",100
        """.utf8))
        precondition(bank.count == 1 && bank[0].cents == -124051 && bank[0].description == "Store \"A\", CA")
        for bad in ["2025-02-29,Cafe,2", "2025-01-01,A,1.234", "2025-01-01,A,B,1", "2025-01-01,A,0"] {
            precondition((try? read(bad)) == nil)
        }
    }
}
