import Foundation

struct BudgetMonth: Identifiable {
    let id: Date
    private(set) var income = 0
    private(set) var spending = 0
    private(set) var count = 0

    static func trend(_ entries: [LedgerEntry], through now: Date, calendar: Calendar = .current) -> [BudgetMonth] {
        guard let month = calendar.dateInterval(of: .month, for: now)?.start else { return [] }
        var totals = (-5...0).compactMap { offset in
            calendar.date(byAdding: .month, value: offset, to: month).map { BudgetMonth(id: $0) }
        }
        guard let start = totals.first?.id else { return [] }
        for entry in entries where entry.day >= start && entry.day <= now {
            guard let index = totals.lastIndex(where: { $0.id <= entry.day }) else { continue }
            if entry.cents < 0 { totals[index].spending -= entry.cents }
            else { totals[index].income += entry.cents }
            totals[index].count += 1
        }
        return totals
    }

    static func limitCents(_ input: String) -> Int? {
        let clean = input.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        guard clean.range(of: #"^[0-9]{1,8}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
              let number = Decimal(string: clean, locale: Locale(identifier: "en_US_POSIX")),
              number > 0, number <= 10_000_000 else { return nil }
        return NSDecimalNumber(decimal: number * 100).intValue
    }
}

struct BalancePoint:Codable,Identifiable {
    let id:UUID
    let account:UUID
    let name:String
    let kind:String
    let category:String
    let cents:Int
    let basis:Int
    let rate:Double
    let payment:Int
    let due:Date
    let date:Date

    var months:Int? {
        guard cents >= 0,basis >= 0,payment > 0,rate.isFinite,(0...100).contains(rate) else { return nil }
        if kind == "Savings" { return Int(ceil(max(0,Double(basis)-Double(cents))/Double(payment))) }
        guard kind == "Debt" else { return nil }
        var left = Double(cents)
        for month in 0...1200 {
            if left <= 0 { return month }
            let interest = (left*rate/1200).rounded()
            if interest >= Double(payment) { return nil }
            left += interest-Double(payment)
        }
        return nil
    }
    static func latest(_ points:[Self]) -> [Self] {
        var seen = Set<UUID>()
        return points.sorted { $0.date > $1.date }.filter { seen.insert($0.account).inserted }
    }
    static func net(_ points:[Self]) -> Decimal {
        latest(points).reduce(Decimal.zero) { result,p in
            result + (p.kind == "Debt" ? -Decimal(p.cents) : p.kind == "Asset" ? Decimal(p.cents) : 0)
        }
    }
}
