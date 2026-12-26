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
