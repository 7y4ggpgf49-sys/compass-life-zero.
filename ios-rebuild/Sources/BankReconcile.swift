import CryptoKit
import Foundation

struct BankLine: Identifiable {
    let id: String
    let entry: LedgerEntry
    let pending: Bool
    var label: String { entry.cents < 0 ? "Expense" : "Income" }

    // Plaid reports debits as positive. The local ledger uses negative debits.
    init?(origin:String,remoteID:String,date:String,name:String,amount:Decimal,
          currency:String?,pending:Bool?,parser:DateFormatter) {
        guard currency == "USD", let pending, !remoteID.isEmpty, !origin.isEmpty,
              !name.isEmpty, name.count <= 500, let day = parser.date(from:date),
              parser.string(from:day) == date, amount != 0, abs(amount) <= 10_000_000 else { return nil }
        let raw = -amount * 100
        let cents = NSDecimalNumber(decimal:raw).intValue
        guard raw == Decimal(cents) else { return nil }
        let key = Data((origin + "\n" + remoteID).utf8)
        self.id = "bank:" + Data(SHA256.hash(data:key)).base64EncodedString()
        self.entry = LedgerEntry(day:day,description:name,cents:cents)
        self.pending = pending
    }

    static func parser() -> DateFormatter {
        let parser = DateFormatter()
        parser.locale = Locale(identifier:"en_US_POSIX")
        parser.calendar = Calendar(identifier:.gregorian)
        parser.timeZone = .current
        parser.dateFormat = "yyyy-MM-dd"
        parser.isLenient = false
        return parser
    }
}
