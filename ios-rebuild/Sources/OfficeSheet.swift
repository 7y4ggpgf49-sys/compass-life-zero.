import Foundation

struct OfficeSheet {
    static let maximumSheets = 8
    var name = "Compass"
    static func validName(_ value: String) -> Bool {
        let forbidden = CharacterSet(charactersIn: ":\\/?*[]").union(.controlCharacters)
        return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            value.utf16.count <= 31 && value.rangeOfCharacter(from: forbidden) == nil &&
            !value.hasPrefix("'") && !value.hasSuffix("'")
    }

    static let columns = Array("ABCDEFGH").map(String.init)
    var cells = Array(repeating: "", count: 400)
    // Imported text must not become an active formula or lose leading zeroes.
    var literal = Set<Int>()
    static func address(_ index: Int) -> String { columns[index % 8] + String(index / 8 + 1) }
    static func index(_ value: String) -> Int? {
        guard let col = columns.firstIndex(of: String(value.prefix(1))),
              let row = Int(value.dropFirst()), (1...50).contains(row),
              address((row-1)*8+col) == value else { return nil }
        return (row-1)*8+col
    }

    // No arbitrary functions, links or scripts. Each expression has one operator.
    func evaluate(_ index: Int, visited: Set<Int> = []) throws -> Double {
        guard !visited.contains(index), visited.count < 12 else { throw OfficeIssue.formula }
        let raw = cells[index].trimmingCharacters(in: .whitespaces)
        if raw.isEmpty { return 0 }
        if let value = Double(raw), value.isFinite { return value }
        guard !literal.contains(index), raw.hasPrefix("="), raw.count <= 32 else { throw OfficeIssue.formula }
        let expr = String(raw.dropFirst()).uppercased()
        let path = visited.union([index])
        func operand(_ value: String) throws -> Double {
            if let literal = Double(value), literal.isFinite { return literal }
            guard let target = Self.index(value) else { throw OfficeIssue.formula }
            return try evaluate(target, visited: path)
        }
        if let function = ["SUM","AVERAGE","MIN","MAX","COUNT"].first(where: { expr.hasPrefix($0 + "(") }), expr.hasSuffix(")") {
            let ends = expr.dropFirst(function.count + 1).dropLast().components(separatedBy: ":")
            guard ends.count == 2, let a = Self.index(ends[0]), let b = Self.index(ends[1]),
                  a/8 <= b/8, a%8 <= b%8 else { throw OfficeIssue.formula }
            var numbers = [Double]()
            for row in a/8...b/8 {
                for col in a%8...b%8 {
                    let target = row*8+col
                    let input = cells[target]
                    if literal.contains(target) { continue }
                    if input.hasPrefix("=") { throw OfficeIssue.formula }
                    if let number = Double(input) {
                        guard number.isFinite else { throw OfficeIssue.formula }
                        numbers.append(number)
                    }
                }
            }
            if function == "COUNT" { return Double(numbers.count) }
            if function == "MIN" { return numbers.min() ?? 0 }
            if function == "MAX" { return numbers.max() ?? 0 }
            let sum = numbers.reduce(0, +)
            if function == "AVERAGE" {
                guard sum.isFinite, !numbers.isEmpty else { throw OfficeIssue.formula }
                return sum / Double(numbers.count)
            }
            guard sum.isFinite else { throw OfficeIssue.formula }
            return sum
        }
        for symbol in ["+", "-", "*", "/"] {
            let parts = expr.components(separatedBy: symbol)
            guard parts.count == 2 else { continue }
            let a = try operand(parts[0]), b = try operand(parts[1])
            let result = symbol == "+" ? a+b : symbol == "-" ? a-b : symbol == "*" ? a*b : a/b
            guard result.isFinite else { throw OfficeIssue.formula }
            return result
        }
        return try operand(expr)
    }

    func display(_ i: Int) -> String {
        guard !literal.contains(i), cells[i].hasPrefix("=") else { return cells[i] }
        guard let number = try? evaluate(i) else { return "#ERROR" }
        return String(number)
    }

    func csv() throws -> Data {
        var lines = [String]()
        let end = (cells.lastIndex(where: { !$0.isEmpty }) ?? 0)/8
        for row in 0...end {
            var fields = [String]()
            for i in (row*8)..<(row*8+8) {
                var value = cells[i]
                if !literal.contains(i), value.hasPrefix("=") { value = String(try evaluate(i)) }
                if Double(value) == nil, let first = value.trimmingCharacters(in: .whitespacesAndNewlines).first,
                   "=+-@".contains(first) { value = "'" + value }
                fields.append("\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\"")
            }
            lines.append(fields.joined(separator: ","))
        }
        return Data(lines.joined(separator: "\r\n").utf8)
    }

    static func csv(_ data: Data) throws -> OfficeSheet {
        guard var text = String(data: data, encoding: .utf8) else { throw OfficeIssue.incompatible }
        if text.first == "\u{FEFF}" { text.removeFirst() }
        var sheet = OfficeSheet(), row = 0, col = 0, quoted = false, closing = false
        var value = ""
        func commit() throws {
            guard row < 50, col < 8 else { throw OfficeIssue.tooLarge }
            sheet.cells[row*8+col] = value
            if value.hasPrefix("=") || (value.hasPrefix("0") && value.count > 1 && !value.hasPrefix("0.")) {
                sheet.literal.insert(row*8+col)
            }
            value = ""
            closing = false
            col += 1
        }
        for char in text {
            if quoted {
                if char == "\"" { quoted = false; closing = true } else { value.append(char) }
            } else if char == "," { try commit() }
            else if char.isNewline { try commit(); row += 1; col = 0 }
            else if char == "\"", closing || value.isEmpty {
                if closing { value.append(char) }
                closing = false
                quoted = true
            } else {
                guard !closing else { throw OfficeIssue.incompatible }
                value.append(char)
            }
        }
        guard !quoted else { throw OfficeIssue.incompatible }
        if text.last?.isNewline != true { try commit() }
        return sheet
    }
}
