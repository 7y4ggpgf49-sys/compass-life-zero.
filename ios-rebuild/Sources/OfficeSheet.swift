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
    static let rows = 1000
    static let capacity = rows * columns.count
    var cells = Array(repeating: "", count: OfficeSheet.capacity)
    // Imported text must not become an active formula or lose leading zeroes.
    var literal = Set<Int>()
    static func address(_ index: Int) -> String { columns[index % 8] + String(index / 8 + 1) }
    static func index(_ value: String) -> Int? {
        guard let col = columns.firstIndex(of: String(value.prefix(1))),
              let row = Int(value.dropFirst()), (1...rows).contains(row),
              address((row-1)*8+col) == value else { return nil }
        return (row-1)*8+col
    }

    static func reference(_ token:String) -> Int? {
        let plain = token.replacingOccurrences(of:"$",with:"")
        guard let i = index(plain) else { return nil }
        let fixedRow = String(plain.prefix(1)) + "$" + String(plain.dropFirst())
        return [plain, "$"+plain, fixedRow, "$"+fixedRow].contains(token) ? i : nil
    }

    mutating func fill(from start:Int, through end:Int, onlyStyle:Bool,workbook:[OfficeSheet] = []) throws {
        guard cells.indices.contains(start),cells.indices.contains(end),
              start/8 <= end/8,start%8 <= end%8 else { throw OfficeIssue.formula }
        let formula = cells[start].hasPrefix("=") && !literal.contains(start)
        if formula && !onlyStyle { guard !cells[start].contains("!") else { throw OfficeIssue.formula }; _ = try evaluate(start,workbook:workbook) }
        var copy = self
        for row in start/8...end/8 {
            for col in start%8...end%8 {
                let i = row*8 + col
                if i == start { continue }
                copy.formats[i] = formats[start]
                if bold.contains(start) { copy.bold.insert(i) } else { copy.bold.remove(i) }
                if onlyStyle { continue }
                guard cells[i].isEmpty, !cells[start].isEmpty else { throw OfficeIssue.formula }
                if literal.contains(start) { copy.literal.insert(i) } else { copy.literal.remove(i) }
                if !formula { copy.cells[i] = cells[start]; continue }
                var result = "", word = ""
                for ch in cells[start].uppercased() + " " {
                    if ch.isLetter || ch.isNumber || ch == "$" || ch == "." { word.append(ch); continue }
                    if let source = Self.reference(word) {
                        let xFixed = word.hasPrefix("$")
                        let yFixed = word.dropFirst(xFixed ? 2 : 1).hasPrefix("$")
                        let x = source%8 + (xFixed ? 0 : col-start%8)
                        let y = source/8 + (yFixed ? 0 : row-start/8)
                        guard x < 8, y < Self.rows else { throw OfficeIssue.formula }
                        result += (xFixed ? "$" : "") + Self.columns[x] + (yFixed ? "$" : "") + String(y+1)
                    } else { result += word }
                    word = ""
                    if ch != " " { result.append(ch) }
                }
                copy.cells[i] = result
            }
        }
        if formula && !onlyStyle {
            for i in cells.indices where cells[i] != copy.cells[i] { _ = try copy.evaluate(i,workbook:workbook) }
        }
        self = copy
    }

    enum Format: Int, CaseIterable {
        case general, decimal, percent, dollars, thousands
        var title: String { ["General","Decimal","Percent","USD","Thousands"][rawValue] }
        var numberID: Int { [0,2,10,164,3][rawValue] }
        func render(_ value: Double) -> String {
            switch self {
            case .general: return String(value)
            case .decimal: return value.formatted(.number.precision(.fractionLength(2)))
            case .percent: return value.formatted(.percent.precision(.fractionLength(2)))
            case .dollars: return value.formatted(.currency(code:"USD"))
            case .thousands: return value.formatted(.number.precision(.fractionLength(0)))
            }
        }
    }
    var formats = [Int:Format]()
    var bold = Set<Int>()
    func style(_ i:Int) -> Int {
        (formats[i] ?? .general).rawValue + (bold.contains(i) ? Format.allCases.count : 0)
    }
    func formatted(_ i:Int,workbook:[OfficeSheet] = []) -> String {
        guard let format = formats[i], format != .general, !literal.contains(i),
              !cells[i].isEmpty, let value = try? evaluate(i,workbook:workbook) else { return display(i,workbook:workbook) }
        return format.render(value)
    }

    func evaluate(_ index:Int, workbook:[OfficeSheet] = []) throws -> Double {
        try Calculation(sheet:self,workbook:workbook).cell(index,[],0)
    }

    // Per-evaluation cache bounds repeated references, including overlapping ranges.
    private final class Calculation {
        let book:[OfficeSheet]
        var cache = [Int:Double]()
        var budget = 20000
        init(sheet:OfficeSheet,workbook:[OfficeSheet]) {
            book = [sheet] + workbook.filter { $0.name.uppercased() != sheet.name.uppercased() }
        }
        func cell(_ index:Int,_ path:Set<Int>,_ tab:Int) throws -> Double {
            let sheet = book[tab]
            let key = tab * OfficeSheet.capacity + index
            budget -= 1
            guard budget >= 0, sheet.cells.indices.contains(index), path.count < 24, !path.contains(key) else { throw OfficeIssue.formula }
            if let value = cache[key] { return value }
            let raw = sheet.cells[index]
            if raw.isEmpty { return 0 }
            if let n = Double(raw), n.isFinite { return n }
            guard raw.hasPrefix("="), !sheet.literal.contains(index), raw.utf8.count <= 256 else { throw OfficeIssue.formula }
            let input = Array(raw.dropFirst().uppercased())
            var parser = Expression(source:input, calc:self, path:path.union([key]),tab:tab)
            let result = try parser.expression(0)
            guard parser.peek == nil, result.isFinite else { throw OfficeIssue.formula }
            cache[key] = result
            return result
        }
    }

    private struct Expression {
        let source:[Character]
        let calc:Calculation
        let path:Set<Int>
        let tab:Int
        mutating func qualifier() throws -> Int? {
            let mark = cursor
            var name = ""
            if take("'") {
                while let c = peek {
                    cursor += 1
                    if c == "'" {
                        if take("'") { name.append(c); continue }
                        break
                    }
                    name.append(c)
                }
                guard take("!") else { throw OfficeIssue.formula }
            } else {
                while let c = peek, c.isLetter || c.isNumber || c == "_" || c == "." {
                    name.append(c); cursor += 1
                }
                guard take("!") else { cursor = mark; return nil }
            }
            guard let id = calc.book.firstIndex(where: { $0.name.uppercased() == name }) else { throw OfficeIssue.formula }
            return id
        }
        var cursor = 0
        var peek:Character? { cursor < source.count ? source[cursor] : nil }
        mutating func take(_ ch:Character) -> Bool {
            guard peek == ch else { return false }
            cursor += 1
            return true
        }
        mutating func token() -> String {
            let start = cursor
            while let c = peek, c.isASCII && (c.isNumber || c.isLetter || c == "." || c == "$") { cursor += 1 }
            return String(source[start..<cursor])
        }
        mutating func expression(_ depth:Int, minimum:Int = 0) throws -> Double {
            guard depth < 16 else { throw OfficeIssue.formula }
            var value:Double
            if take("(") {
                value = try expression(depth+1)
                guard take(")") else { throw OfficeIssue.formula }
            } else if take("-") {
                value = try -expression(depth+1,minimum:3)
            } else {
                let other = try qualifier()
                let word = token()
                if let other {
                    guard let address = OfficeSheet.reference(word) else { throw OfficeIssue.formula }
                    value = try calc.cell(address,path,other)
                } else if let number = Double(word), number.isFinite { value = number }
                else if let address = OfficeSheet.reference(word) { value = try calc.cell(address,path,tab) }
                else if take("(") { value = try function(word,depth+1) }
                else { throw OfficeIssue.formula }
            }
            if take("%") { value /= 100 }
            while let op = peek, let priority = Self.precedence[op], priority >= minimum {
                cursor += 1
                let rhs = try expression(depth+1,minimum:priority+1)
                switch op {
                case "+": value += rhs
                case "-": value -= rhs
                case "*": value *= rhs
                case "/": value /= rhs
                case "^": value = pow(value,rhs)
                default: throw OfficeIssue.formula
                }
                guard value.isFinite else { throw OfficeIssue.formula }
            }
            guard value.isFinite else { throw OfficeIssue.formula }
            return value
        }
        static let precedence:[Character:Int] = ["+":1,"-":1,"*":2,"/":2,"^":3]

        mutating func comparison() -> String {
            if take("<") { return take("=") ? "<=" : take(">") ? "<>" : "<" }
            if take(">") { return take("=") ? ">=" : ">" }
            return take("=") ? "=" : ""
        }
        static func matches(_ x:Double,_ op:String,_ y:Double) -> Bool {
            switch op {
            case "<": return x < y
            case ">": return x > y
            case "<=": return x <= y
            case ">=": return x >= y
            case "<>": return x != y
            default: return x == y
            }
        }
        mutating func conditional(_ name:String,_ depth:Int) throws -> Double {
            if name == "IF" {
                let left = try expression(depth)
                let op = comparison()
                let right = op.isEmpty ? 0 : try expression(depth)
                guard take(",") else { throw OfficeIssue.formula }
                let yes = try expression(depth)
                guard take(",") else { throw OfficeIssue.formula }
                let no = try expression(depth)
                guard take(")") else { throw OfficeIssue.formula }
                return Self.matches(left,op.isEmpty ? "<>" : op,right) ? yes : no
            }
            let sourceTab = try qualifier() ?? tab
            guard let start = OfficeSheet.reference(token()), take(":"),
                  let end = OfficeSheet.reference(token()), start/8 <= end/8, start%8 <= end%8, take(",") else { throw OfficeIssue.formula }
            let op: String, threshold: Double
            if take("\"") {
                op = comparison()
                let sign = take("-") ? -1.0 : 1.0
                guard let number = Double(token()), number.isFinite, take("\"") else { throw OfficeIssue.formula }
                threshold = sign * number
            } else {
                op = "="
                threshold = try expression(depth)
            }
            var offset = 0, sumTab = sourceTab
            if name != "COUNTIF", take(",") {
                sumTab = try qualifier() ?? tab
                guard let a = OfficeSheet.reference(token()),take(":"),let b = OfficeSheet.reference(token()),
                      b/8-a/8 == end/8-start/8,b%8-a%8 == end%8-start%8 else { throw OfficeIssue.formula }
                offset = a - start
            }
            guard take(")") else { throw OfficeIssue.formula }
            var sum = 0.0, count = 0.0
            for row in start/8...end/8 {
                for col in start%8...end%8 {
                    let i = row*8+col, j = i+offset
                    let raw = calc.book[sourceTab].cells[i]
                    guard !calc.book[sourceTab].literal.contains(i), !raw.isEmpty,
                          Double(raw) != nil || raw.hasPrefix("="),
                          Self.matches(try calc.cell(i,path,sourceTab),op,threshold) else { continue }
                    if name != "COUNTIF" {
                        let input = calc.book[sumTab].cells[j]
                        guard !calc.book[sumTab].literal.contains(j), !input.isEmpty,
                              Double(input) != nil || input.hasPrefix("=") else { continue }
                        sum += try calc.cell(j,path,sumTab)
                    }
                    count += 1
                }
            }
            if name == "COUNTIF" { return count }
            return name == "SUMIF" ? sum : sum/count
        }

        mutating func function(_ name:String,_ depth:Int) throws -> Double {
            if ["IF","COUNTIF","SUMIF","AVERAGEIF"].contains(name) { return try conditional(name,depth) }
            let aggregate = ["SUM","COUNT","MIN","MAX","PRODUCT","AVERAGE","MEDIAN","SUMSQ","STDEV","VAR","STDEVP","VARP"].contains(name)
            let scalar = ["ABS","ROUND","SQRT","MOD","POWER","INT","ROUNDUP","ROUNDDOWN","SIGN","EXP","LN","LOG10","TRUNC","PI"].contains(name)
            guard aggregate || scalar else { throw OfficeIssue.formula }
            if name == "PI", take(")") { return Double.pi }
            var values = [Double]()
            repeat {
                let start = cursor
                let sourceTab = try qualifier() ?? tab
                if let first = OfficeSheet.reference(token()), take(":") {
                    guard aggregate,
                          let last = OfficeSheet.reference(token()), first/8 <= last/8, first%8 <= last%8 else { throw OfficeIssue.formula }
                    for row in first/8...last/8 {
                        for column in first%8...last%8 {
                            let i = row*8+column, raw = calc.book[sourceTab].cells[i]
                            guard !calc.book[sourceTab].literal.contains(i), !raw.isEmpty,
                                  Double(raw) != nil || raw.hasPrefix("=") else { continue }
                            values.append(try calc.cell(i,path,sourceTab))
                        }
                    }
                } else {
                    cursor = start
                    values.append(try expression(depth))
                }
            } while take(",")
            guard take(")") else { throw OfficeIssue.formula }
            switch name {
            case "COUNT": return Double(values.count)
            case "MIN": return values.min() ?? 0
            case "MAX": return values.max() ?? 0
            case "SUM": return values.reduce(0,+)
            case "PRODUCT": return values.isEmpty ? 0 : values.reduce(1,*)
            case "AVERAGE" where !values.isEmpty: return values.reduce(0,+)/Double(values.count)
            case "MEDIAN" where !values.isEmpty:
                let sorted = values.sorted()
                return (sorted[(sorted.count-1)/2]+sorted[sorted.count/2])/2
            case "SUMSQ": return values.reduce(0) { $0 + $1 * $1 }
            case "STDEV","VAR","STDEVP","VARP":
                let divisor = values.count - (name.hasSuffix("P") ? 0 : 1)
                guard divisor > 0 else { throw OfficeIssue.formula }
                let mean = values.reduce(0,+) / Double(values.count)
                let variance = values.reduce(0.0) { $0 + ($1 - mean) * ($1 - mean) } / Double(divisor)
                return name.hasPrefix("STDEV") ? sqrt(variance) : variance
            case "SIGN" where values.count == 1: return values[0] == 0 ? 0 : (values[0] < 0 ? -1 : 1)
            case "EXP" where values.count == 1: return exp(values[0])
            case "LN" where values.count == 1: return log(values[0])
            case "LOG10" where values.count == 1: return log10(values[0])
            case "TRUNC" where values.count == 1: return values[0].rounded(.towardZero)
            case "ABS" where values.count == 1: return abs(values[0])
            case "INT" where values.count == 1: return floor(values[0])
            case "SQRT" where values.count == 1: return sqrt(values[0])
            case "MOD" where values.count == 2: return values[0] - values[1] * floor(values[0]/values[1])
            case "POWER" where values.count == 2: return pow(values[0],values[1])
            case "ROUND","ROUNDUP","ROUNDDOWN","TRUNC":
                guard values.count == 2 && abs(values[1]) <= 12 && values[1].rounded() == values[1] else { throw OfficeIssue.formula }
                let mode: FloatingPointRoundingRule = name == "ROUND" ? .toNearestOrAwayFromZero : name == "ROUNDUP" ? .awayFromZero : .towardZero
                let scale = pow(10.0,values[1])
                return (values[0]*scale).rounded(mode)/scale
            default: throw OfficeIssue.formula
            }
        }
    }

    func display(_ i: Int,workbook:[OfficeSheet] = []) -> String {
        guard !literal.contains(i), cells[i].hasPrefix("=") else { return cells[i] }
        guard let number = try? evaluate(i,workbook:workbook) else { return "#ERROR" }
        return String(number)
    }

    func csv(workbook:[OfficeSheet] = []) throws -> Data {
        var lines = [String]()
        let end = (cells.lastIndex(where: { !$0.isEmpty }) ?? 0)/8
        for row in 0...end {
            var fields = [String]()
            for i in (row*8)..<(row*8+8) {
                var value = cells[i]
                if !literal.contains(i), value.hasPrefix("=") { value = String(try evaluate(i,workbook:workbook)) }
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
            guard row < Self.rows, col < 8 else { throw OfficeIssue.tooLarge }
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
