import Foundation

struct OfficeSheet: Codable, Equatable {
    static let maximumSheets = 8
    var name = "Compass"
    static func validName(_ value: String) -> Bool {
        let forbidden = CharacterSet(charactersIn: ":\\/?*[]").union(.controlCharacters)
        return !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty &&
            value.utf16.count <= 31 && value.rangeOfCharacter(from: forbidden) == nil &&
            !value.hasPrefix("'") && !value.hasSuffix("'")
    }

    static let columns = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ").map(String.init)
    static let rows = 2000
    static let width = columns.count
    static let capacity = rows * columns.count
    var cells = Array(repeating: "", count: OfficeSheet.capacity)
    // Imported text must not become an active formula or lose leading zeroes.
    var literal = Set<Int>()
    static func address(_ index: Int) -> String { columns[index % OfficeSheet.width] + String(index / OfficeSheet.width + 1) }
    static func index(_ value: String) -> Int? {
        guard let col = columns.firstIndex(of: String(value.prefix(1))),
              let row = Int(value.dropFirst()), (1...rows).contains(row),
              address((row-1)*OfficeSheet.width+col) == value else { return nil }
        return (row-1)*OfficeSheet.width+col
    }

    static func reference(_ token:String) -> Int? {
        let plain = token.replacingOccurrences(of:"$",with:"")
        guard let i = index(plain) else { return nil }
        let fixedRow = String(plain.prefix(1)) + "$" + String(plain.dropFirst())
        return [plain, "$"+plain, fixedRow, "$"+fixedRow].contains(token) ? i : nil
    }

    mutating func fill(from start:Int, through end:Int, onlyStyle:Bool,workbook:[OfficeSheet] = []) throws {
        guard cells.indices.contains(start),cells.indices.contains(end),
              start/OfficeSheet.width <= end/OfficeSheet.width,start%OfficeSheet.width <= end%OfficeSheet.width else { throw OfficeIssue.formula }
        let formula = cells[start].hasPrefix("=") && !literal.contains(start)
        if formula && !onlyStyle { guard !cells[start].contains("!") else { throw OfficeIssue.formula }; _ = try evaluate(start,workbook:workbook) }
        var copy = self
        for row in start/OfficeSheet.width...end/OfficeSheet.width {
            for col in start%OfficeSheet.width...end%OfficeSheet.width {
                let i = row*OfficeSheet.width + col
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
                        let x = source%OfficeSheet.width + (xFixed ? 0 : col-start%OfficeSheet.width)
                        let y = source/OfficeSheet.width + (yFixed ? 0 : row-start/OfficeSheet.width)
                        guard x < OfficeSheet.width, y < Self.rows else { throw OfficeIssue.formula }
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

    enum Format: Int, Codable, CaseIterable {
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
        var budget = 150000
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
                  let end = OfficeSheet.reference(token()), start/OfficeSheet.width <= end/OfficeSheet.width, start%OfficeSheet.width <= end%OfficeSheet.width, take(",") else { throw OfficeIssue.formula }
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
                      b/OfficeSheet.width-a/OfficeSheet.width == end/OfficeSheet.width-start/OfficeSheet.width,b%OfficeSheet.width-a%OfficeSheet.width == end%OfficeSheet.width-start%OfficeSheet.width else { throw OfficeIssue.formula }
                offset = a - start
            }
            guard take(")") else { throw OfficeIssue.formula }
            var sum = 0.0, count = 0.0
            for row in start/OfficeSheet.width...end/OfficeSheet.width {
                for col in start%OfficeSheet.width...end%OfficeSheet.width {
                    let i = row*OfficeSheet.width+col, j = i+offset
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

        private struct Grid {
            let tab, first, rows, cols: Int
            func position(_ row:Int,_ col:Int) -> Int { first + row * OfficeSheet.width + col }
        }
        private mutating func grid() throws -> Grid {
            let sheet = try qualifier() ?? tab
            guard let a = OfficeSheet.reference(token()),take(":"),let b = OfficeSheet.reference(token()) else { throw OfficeIssue.formula }
            let w = OfficeSheet.width
            guard b/w >= a/w, b%w >= a%w else { throw OfficeIssue.formula }
            return Grid(tab:sheet,first:a,rows:b/w-a/w+1,cols:b%w-a%w+1)
        }
        private mutating func ordinal(_ maxValue:Int,_ depth:Int) throws -> Int {
            let value = try expression(depth)
            guard value >= 1, value <= Double(maxValue), value == floor(value) else { throw OfficeIssue.formula }
            return Int(value)-1
        }
        private mutating func lookup(_ name:String,_ depth:Int) throws -> Double {
            if name == "INDEX" {
                let range = try grid()
                guard take(",") else { throw OfficeIssue.formula }
                let row = try ordinal(range.rows,depth)
                guard take(",") else { throw OfficeIssue.formula }
                let col = try ordinal(range.cols,depth)
                guard take(")") else { throw OfficeIssue.formula }
                return try calc.cell(range.position(row,col),path,range.tab)
            }
            if name == "SUMPRODUCT" {
                let a = try grid()
                guard take(",") else { throw OfficeIssue.formula }
                let b = try grid()
                guard a.rows == b.rows, a.cols == b.cols, take(")") else { throw OfficeIssue.formula }
                var result = 0.0
                for row in 0..<a.rows {
                    for col in 0..<a.cols {
                        let lhs = try calc.cell(a.position(row,col),path,a.tab)
                        result += lhs * (try calc.cell(b.position(row,col),path,b.tab))
                    }
                }
                return result
            }
            let key = try expression(depth)
            guard take(",") else { throw OfficeIssue.formula }
            let range = try grid()
            guard take(",") else { throw OfficeIssue.formula }
            let column:Int
            if name == "MATCH" {
                guard range.cols == 1 || range.rows == 1 else { throw OfficeIssue.formula }
                column = 0
            } else {
                column = try ordinal(range.cols,depth)
                guard take(",") else { throw OfficeIssue.formula }
            }
            let mode = token()
            guard (mode == "0" || mode == "FALSE"), take(")") else { throw OfficeIssue.formula }
            let across = name == "MATCH" && range.rows == 1
            let source = calc.book[range.tab]
            for offset in 0..<(across ? range.cols : range.rows) {
                let index = range.position(across ? 0 : offset,across ? offset : 0)
                let value = source.cells[index]
                guard !source.literal.contains(index), Double(value) != nil || value.hasPrefix("=") else { continue }
                if try calc.cell(index,path,range.tab) == key {
                    if name == "MATCH" { return Double(offset+1) }
                    return try calc.cell(range.position(offset,column),path,range.tab)
                }
            }
            throw OfficeIssue.formula
        }

        private mutating func multiFilter(_ name:String,_ depth:Int) throws -> Double {
            var target:Grid?
            if name != "COUNTIFS" {
                target = try grid()
                guard take(",") else { throw OfficeIssue.formula }
            }
            var conditions = [(Grid,String,Double)]()
            repeat {
                let region = try grid()
                if let size = target ?? conditions.first?.0 {
                    guard region.rows == size.rows, region.cols == size.cols else { throw OfficeIssue.formula }
                }
                guard take(","), conditions.count < 8 else { throw OfficeIssue.formula }
                if take("\"") {
                    let op = comparison()
                    let sign = take("-") ? -1.0 : 1.0
                    guard let value = Double(token()), value.isFinite, take("\"") else { throw OfficeIssue.formula }
                    conditions.append((region,op,value*sign))
                } else {
                    conditions.append((region,"=",try expression(depth)))
                }
            } while take(",")
            guard take(")"), let size = conditions.first?.0 else { throw OfficeIssue.formula }
            var sum = 0.0, count = 0.0
            for row in 0..<size.rows {
                columns: for col in 0..<size.cols {
                    for (region,op,threshold) in conditions {
                        let index = region.position(row,col)
                        let sheet = calc.book[region.tab]
                        guard !sheet.literal.contains(index), !sheet.cells[index].isEmpty,
                              Double(sheet.cells[index]) != nil || sheet.cells[index].hasPrefix("="),
                              Self.matches(try calc.cell(index,path,region.tab),op,threshold) else { continue columns }
                    }
                    if let target {
                        let cell = target.position(row,col)
                        let sheet = calc.book[target.tab]
                        guard !sheet.literal.contains(cell), !sheet.cells[cell].isEmpty,
                              Double(sheet.cells[cell]) != nil || sheet.cells[cell].hasPrefix("=") else { continue }
                        sum += try calc.cell(cell,path,target.tab)
                    }
                    count += 1
                }
            }
            if name == "COUNTIFS" { return count }
            return name == "SUMIFS" ? sum : sum/count
        }

        mutating func function(_ name:String,_ depth:Int) throws -> Double {
            if ["SUMIFS","COUNTIFS","AVERAGEIFS"].contains(name) { return try multiFilter(name,depth) }
            if ["VLOOKUP","INDEX","MATCH","SUMPRODUCT"].contains(name) { return try lookup(name,depth) }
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
                          let last = OfficeSheet.reference(token()), first/OfficeSheet.width <= last/OfficeSheet.width, first%OfficeSheet.width <= last%OfficeSheet.width else { throw OfficeIssue.formula }
                    for row in first/OfficeSheet.width...last/OfficeSheet.width {
                        for column in first%OfficeSheet.width...last%OfficeSheet.width {
                            let i = row*OfficeSheet.width+column, raw = calc.book[sourceTab].cells[i]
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
        let end = (cells.lastIndex(where: { !$0.isEmpty }) ?? 0)/OfficeSheet.width
        for row in 0...end {
            var fields = [String]()
            for i in (row*OfficeSheet.width)..<(row*OfficeSheet.width+OfficeSheet.width) {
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
            guard row < Self.rows, col < OfficeSheet.width else { throw OfficeIssue.tooLarge }
            sheet.cells[row*OfficeSheet.width+col] = value
            if value.hasPrefix("=") || (value.hasPrefix("0") && value.count > 1 && !value.hasPrefix("0.")) {
                sheet.literal.insert(row*OfficeSheet.width+col)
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
