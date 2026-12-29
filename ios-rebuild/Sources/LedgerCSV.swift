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
            case .row(let n): return "Check line \(n). Use YYYY-MM-DD or MM/DD/YYYY, a description and signed USD with up to two decimal places."
            }
        }
    }

    static func parse(_ data: Data, calendar: Calendar = .current) throws -> [LedgerEntry] {
        guard data.count <= 1_000_000, let text = String(data: data, encoding: .utf8) else { throw Invalid.format }
        let lines = text.split(whereSeparator: { $0.isNewline })
        guard (2...2001).contains(lines.count),
              let names = fields(lines[0].trimmingCharacters(in:CharacterSet(charactersIn:"\u{feff}"))),
              names.count <= 40 else { throw Invalid.format }
        let header = names.map { $0.lowercased().trimmingCharacters(in:.whitespaces) }
        func column(_ options: [String]) throws -> Int {
            let matches = header.indices.filter { options.contains(header[$0]) }
            guard matches.count == 1, let index = matches.first else { throw Invalid.format }
            return index
        }
        let when = try column(["date","transaction date"])
        let label = try column(["description","transaction description","merchant"])
        let value = try column(["amount","transaction amount"])
        let date = DateFormatter()
        date.locale = Locale(identifier: "en_US_POSIX")
        date.calendar = Calendar(identifier: .gregorian)
        date.timeZone = calendar.timeZone
        date.dateFormat = "yyyy-MM-dd"
        return try lines.enumerated().dropFirst().map { index, line in
            let error = Invalid.row(index + 1)
            guard let cells = fields(String(line)), cells.count == header.count else { throw error }
            let stamp = cells[when].trimmingCharacters(in:.whitespaces)
            date.dateFormat = stamp.contains("/") ? "MM/dd/yyyy" : "yyyy-MM-dd"
            let raw = cells[value].trimmingCharacters(in:.whitespaces)
            guard raw.range(of:#"^-?\$?(?:[0-9]+|[0-9]{1,3}(?:,[0-9]{3})+)(?:\.[0-9]{1,2})?$"#,options:.regularExpression) != nil else { throw error }
            let amount = raw.replacingOccurrences(of:"$",with:"").replacingOccurrences(of:",",with:"")
            let note = cells[label].trimmingCharacters(in:.whitespaces)
            guard !note.isEmpty, note.count <= 500,
                  let day = date.date(from: stamp), date.string(from: day) == stamp,
                  amount.range(of: #"^-?[0-9]{1,8}(\.[0-9]{1,2})?$"#, options: .regularExpression) != nil,
                  let decimal = Decimal(string: amount, locale: date.locale),
                  decimal != 0, abs(decimal) <= 10_000_000 else { throw error }
            return LedgerEntry(day: day, description: note, cents: NSDecimalNumber(decimal: decimal * 100).intValue)
        }
    }

    // Single-line CSV records only. An ambiguous or malformed row rejects the whole file.
    private static func fields(_ line: String) -> [String]? {
        var result = [String]()
        var field = ""
        var quoted = false
        var closed = false
        for c in line {
            if quoted {
                if c == "\"" { quoted = false; closed = true }
                else { field.append(c) }
            } else if c == "," {
                guard result.count < 40 else { return nil }
                result.append(field)
                field = ""
                closed = false
            } else if c == "\"" && (field.isEmpty || closed) {
                if closed { field.append(c) }
                quoted = true
                closed = false
            } else if closed || c == "\"" { return nil }
            else { field.append(c) }
        }
        guard !quoted else { return nil }
        return result + [field]
    }
}

extension LedgerEntry {
    var matchKey:LedgerEntry {
        let normalized = description.lowercased().split(whereSeparator:{ $0.isWhitespace }).joined(separator:" ")
        return LedgerEntry(day:day,description:normalized,cents:cents)
    }
}
