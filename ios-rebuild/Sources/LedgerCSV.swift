import Foundation

struct LedgerEntry: Hashable {
    let day: Date
    let description: String
    let cents: Int

    enum Invalid: LocalizedError {
        case format, row(Int)
        var errorDescription: String? {
            switch self {
            case .format: return "Use UTF-8 CSV with Date,Description,Amount and 1–2000 transactions."
            case .row(let n): return "Check line \(n). Use YYYY-MM-DD, a description and signed USD with up to two decimal places."
            }
        }
    }

    static func parse(_ data: Data, calendar: Calendar = .current) throws -> [LedgerEntry] {
        guard data.count <= 1_000_000, let text = String(data: data, encoding: .utf8) else { throw Invalid.format }
        let lines = text.split(whereSeparator: { $0.isNewline })
        guard (2...2001).contains(lines.count),
              lines[0].lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "\u{feff}")) == "date,description,amount"
        else { throw Invalid.format }
        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.calendar = Calendar(identifier: .gregorian)
        date.timeZone = calendar.timeZone
        date.dateFormat = "yyyy-MM-dd"
        return try lines.enumerated().dropFirst().map { index, line in
            let error = Invalid.row(index + 1)
            guard let first = line.firstIndex(of: ","), let last = line.lastIndex(of: ","), first < last else { throw error }
            let stamp = String(line[..<first])
            let amount = String(line[line.index(after: last)...])
            var note = String(line[line.index(after: first)..<last])
            if note.count >= 2 && note.first == "\"" && note.last == "\"" {
                let raw = String(note.dropFirst().dropLast())
                guard !raw.replacingOccurrences(of: "\"\"", with: "").contains("\"") else { throw error }
                note = raw.replacingOccurrences(of: "\"\"", with: "\"")
            } else if note.contains(",") || note.contains("\"") { throw error }
            note = note.trimmingCharacters(in: .whitespaces)
            guard !note.isEmpty, note.count <= 500,
                  let day = date.date(from: stamp), date.string(from: day) == stamp,
                  amount.range(of: #"^-?[0-9]{1,8}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
                  let decimal = Decimal(string: amount, locale: date.locale),
                  decimal != 0, abs(decimal) <= 10_000_000 else { throw error }
            return LedgerEntry(day: day, description: note, cents: NSDecimalNumber(decimal: decimal * 100).intValue)
        }
    }
}
