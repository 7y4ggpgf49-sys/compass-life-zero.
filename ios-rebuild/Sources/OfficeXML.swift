import Foundation

struct OfficeRun: Equatable, Sendable {
    var text = ""
    var bold = false
    var italic = false
    var underline = false
    var strike = false
    var halfPoints: Int?
    var color: String?
    var font: String?

    static func validColor(_ hex: String) -> Bool {
        hex.utf8.count == 6 && hex.utf8.allSatisfy { (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0) }
    }

    func xml() throws -> String {
        var attributes = ""
        if let font {
            guard font.count <= 100, !font.contains("\""), !font.contains(where: { $0.isNewline }) else { throw OfficeIssue.incompatible }
            let family = OfficeXML.escape(font)
            attributes += "<w:rFonts w:ascii=\"\(family)\" w:hAnsi=\"\(family)\"/>"
        }
        if bold { attributes += "<w:b/>" }
        if italic { attributes += "<w:i/>" }
        if strike { attributes += "<w:strike/>" }
        if let color {
            guard Self.validColor(color) else { throw OfficeIssue.incompatible }
            attributes += "<w:color w:val=\"\(color)\"/>"
        }
        if let halfPoints {
            guard (2...1638).contains(halfPoints) else { throw OfficeIssue.incompatible }
            attributes += "<w:sz w:val=\"\(halfPoints)\"/>"
        }
        if underline { attributes += "<w:u w:val=\"single\"/>" }
        let wrap = "</w:t><w:br/><w:t xml:space=\"preserve\">"
        let escaped = OfficeXML.escape(text).replacingOccurrences(of: "\n", with: wrap)
            .replacingOccurrences(of: "\t", with: "</w:t><w:tab/><w:t xml:space=\"preserve\">")
        return "<w:r><w:rPr>\(attributes)</w:rPr><w:t xml:space=\"preserve\">\(escaped)</w:t></w:r>"
    }
}

struct OfficeParagraph: Equatable, Sendable {
    var alignment = "left"
    var after: Int?
    var runs: [OfficeRun] = []
    var text: String { runs.map(\.text).joined() }

    static func plain(_ text: String, title: Bool) -> [Self] {
        text.components(separatedBy: "\n").enumerated().map { index, line in
            var run = OfficeRun(text: line)
            if title && index == 0 { run.bold = true; run.halfPoints = 36 }
            return Self(runs: [run])
        }
    }

    func xml() throws -> String {
        guard ["left","right","center","both"].contains(alignment), !runs.isEmpty else { throw OfficeIssue.incompatible }
        var properties = ""
        if let after {
            guard (0...31680).contains(after) else { throw OfficeIssue.incompatible }
            properties += "<w:spacing w:after=\"\(after)\"/>"
        }
        properties += "<w:jc w:val=\"\(alignment)\"/>"
        let content = try runs.map { try $0.xml() }.joined()
        return "<w:p><w:pPr>\(properties)</w:pPr>\(content)</w:p>"
    }
}

enum OfficeXML {
    static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
    static func export(text: String, sheet: OfficeSheet, word: Bool) throws -> Data {
        try export(text: text, sheets: [sheet], word: word)
    }

    static func export(text: String, sheets: [OfficeSheet], word: Bool, formatTitle: Bool = false, styled: [OfficeParagraph]? = nil) throws -> Data {
        if !word {
            guard !sheets.isEmpty, sheets.count <= OfficeSheet.maximumSheets,
                  sheets.reduce(0, { total, page in total + page.cells.reduce(0, { $0 + $1.utf8.count }) }) <= 300_000
            else { throw OfficeIssue.tooLarge }
            guard sheets.allSatisfy({ OfficeSheet.validName($0.name) && $0.cells.count == 400 }),
                  Set(sheets.map { $0.name.lowercased() }).count == sheets.count else { throw OfficeIssue.incompatible }
        }
        let rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let main = word ? "word/document.xml" : "xl/workbook.xml"
        let family = word ? "wordprocessingml.document" : "spreadsheetml.sheet"
        let mime = "application/vnd.openxmlformats-officedocument."
        let sheetType = word ? "" : sheets.indices.map { index in
            #"<Override PartName="/xl/worksheets/sheet\#(index + 1).xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>"#
        }.joined()
        let types = """
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
        <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
        <Override PartName="/\(main)" ContentType="\(mime)\(family).main+xml"/>\(sheetType)</Types>
        """
        func relationships(_ type: String, _ path: String) -> String {
            """
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
            <Relationship Id="rId1" Type="\(rel)/\(type)" Target="\(path)"/></Relationships>
            """
        }
        var files = [("[Content_Types].xml", types), ("_rels/.rels", relationships("officeDocument", main))]
        var expected: [OfficeParagraph] = []
        if word {
            guard text.utf8.count <= 300_000 else { throw OfficeIssue.tooLarge }
            expected = styled ?? OfficeParagraph.plain(text, title: formatTitle)
            guard expected.count <= 5000, expected.reduce(0, { $0 + $1.runs.count }) <= 15000 else { throw OfficeIssue.tooLarge }
            let paragraphs = try expected.map { try $0.xml() }.joined()
            files.append((main, """
            <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>\(paragraphs)</w:body></w:document>
            """))
        } else {
            let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
            let entries = sheets.enumerated().map { index, page in
                let name = escape(page.name).replacingOccurrences(of: "\"", with: "&quot;")
                return #"<sheet name="\#(name)" sheetId="\#(index + 1)" r:id="rId\#(index + 1)"/>"#
            }.joined()
            let links = sheets.indices.map { index in
                #"<Relationship Id="rId\#(index + 1)" Type="\#(rel)/worksheet" Target="worksheets/sheet\#(index + 1).xml"/>"#
            }.joined()
            files.append((main, """
            <workbook xmlns="\(ns)" xmlns:r="\(rel)"><sheets>\(entries)</sheets></workbook>
            """))
            files.append(("xl/_rels/workbook.xml.rels", """
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\(links)</Relationships>
            """))
            for (index, sheet) in sheets.enumerated() {
                var xml = "<worksheet xmlns=\"\(ns)\"><sheetData>"
                for row in 0..<50 {
                    xml += "<row r=\"\(row+1)\">"
                    for i in row*8..<(row*8+8) where !sheet.cells[i].isEmpty {
                        let raw = sheet.cells[i]
                        xml += "<c r=\"\(OfficeSheet.address(i))\""
                        if !sheet.literal.contains(i), raw.hasPrefix("=") {
                            let result = try sheet.evaluate(i)
                            xml += "><f>\(escape(String(raw.dropFirst()).uppercased()))</f><v>\(result)</v></c>"
                        } else if !sheet.literal.contains(i), let n = Double(raw), n.isFinite,
                                  !(raw.hasPrefix("0") && raw.count > 1 && !raw.hasPrefix("0.")) {
                            xml += "><v>\(n)</v></c>"
                        } else {
                            xml += " t=\"inlineStr\"><is><t xml:space=\"preserve\">\(escape(raw))</t></is></c>"
                        }
                    }
                    xml += "</row>"
                }
                files.append(("xl/worksheets/sheet\(index + 1).xml",xml + "</sheetData></worksheet>"))
            }
        }
        guard files.allSatisfy({ $0.1.utf8.count < 2_000_000 }) else { throw OfficeIssue.tooLarge }
        for (_, xml) in files {
            guard xml.unicodeScalars.allSatisfy({ scalar in
                switch scalar.value {
                case 9, 10, 13, 32...0xD7FF, 0xE000...0xFFFD, 0x10000...0x10FFFF: return true
                default: return false
                }
            }) else { throw OfficeIssue.incompatible }
        }
        let bytes = OfficePackage.pack(files)
        guard bytes.count <= 5_000_000 else { throw OfficeIssue.tooLarge }
        let check = OfficeReader()
        try check.read(bytes, word: word)
        if word {
            guard check.text == text, check.document == expected else { throw OfficeIssue.incompatible }
        } else {
            guard check.sheets.count == sheets.count else { throw OfficeIssue.incompatible }
            for (original, copy) in zip(sheets, check.sheets) {
                guard original.name == copy.name else { throw OfficeIssue.incompatible }
                for i in original.cells.indices where original.cells[i] != copy.cells[i] {
                    if original.cells[i].hasPrefix("="), !original.literal.contains(i),
                       original.cells[i].uppercased() == copy.cells[i] { continue }
                    guard !original.literal.contains(i), let n = Double(original.cells[i]),
                          n == Double(copy.cells[i]) else { throw OfficeIssue.incompatible }
                }
            }
        }
        return bytes
    }
}

final class OfficeReader: NSObject, XMLParserDelegate {
    private(set) var sheets = [OfficeSheet]()
    private var page = OfficeSheet()
    var sheet: OfficeSheet { sheets.first ?? OfficeSheet() }
    var text = "", strings = [String]()
    private(set) var document: [OfficeParagraph] = []
    private var paragraph = OfficeParagraph()
    private var run = OfficeRun()
    private var hasRun = false
    private var runCount = 0
    private var seen = Set<Int>()
    private var position: Int?, type = "", current = "", part = "", formula = ""
    private var shared = false, word = false, paragraphs = 0, bytes = 0
    func read(_ data: Data, word: Bool) throws {
        guard data.count <= 5_000_000 else { throw OfficeIssue.tooLarge }
        self.word = word
        document = []; hasRun = false; runCount = 0; part = ""; position = nil
        sheets = []; strings = []; text = ""; bytes = 0; paragraphs = 0; shared = false
        if word {
            guard let xml = try OfficePackage.member("word/document.xml", in: data) else { throw OfficeIssue.incompatible }
            try parse(xml)
            guard !document.isEmpty else { throw OfficeIssue.incompatible }
            text = document.map(\.text).joined(separator: "\n")
            guard text.utf8.count <= 300_000 else { throw OfficeIssue.tooLarge }
            return
        }
        let pages = try WorkbookMap().resolve(data)
        if let list = try OfficePackage.member("xl/sharedStrings.xml", in: data) {
            shared = true
            try parse(list)
            shared = false
        }
        for (name, path) in pages {
            guard let xml = try OfficePackage.member(path, in: data) else { throw OfficeIssue.incompatible }
            page = OfficeSheet(name: name)
            seen = []
            position = nil
            try parse(xml)
            sheets.append(page)
        }
    }
    private func parse(_ xml: Data) throws {
        guard let raw = String(data: xml, encoding: .utf8), !raw.contains("<!"), !raw.contains("\u{0}") else { throw OfficeIssue.incompatible }
        let parser = XMLParser(data: xml)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = self
        guard parser.parse(), parser.parserError == nil else { throw OfficeIssue.incompatible }
    }
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String:String]) {
        if word {
            let value = attributes["w:val"] ?? attributes["val"] ?? ""
            let enabled = !["0","false","off","none"].contains(value.lowercased())
            switch name {
            case "p":
                paragraphs += 1
                guard paragraphs <= 5000 else { parser.abortParsing(); return }
                paragraph = OfficeParagraph()
            case "jc":
                if ["left","right","center","both"].contains(value) { paragraph.alignment = value }
            case "spacing":
                if let after = Int(attributes["w:after"] ?? attributes["after"] ?? ""), (0...31680).contains(after) { paragraph.after = after }
            case "r":
                runCount += 1
                guard runCount <= 15000 else { parser.abortParsing(); return }
                run = OfficeRun(); hasRun = true
            case "b": run.bold = enabled
            case "i": run.italic = enabled
            case "u": run.underline = enabled
            case "strike": run.strike = enabled
            case "sz":
                if let size = Int(value), (2...1638).contains(size) { run.halfPoints = size }
            case "color": if OfficeRun.validColor(value) { run.color = value }
            case "rFonts": run.font = attributes["w:ascii"] ?? attributes["ascii"]
            case "tab": if hasRun { run.text += "\t" }
            case "br", "cr": if hasRun { run.text += "\n" }
            default: break
            }
            part = name
            return
        }
        if name == "si" || name == "c" { current = ""; formula = "" }
        if name == "c" && !word {
            position = OfficeSheet.index(attributes["r"] ?? "")
            type = attributes["t"] ?? ""
            guard !shared, let cell = position, seen.insert(cell).inserted else { parser.abortParsing(); return }
        }
        if !word && name == "f" && (attributes["t"] ?? "normal") != "normal" {
            parser.abortParsing()
            return
        }
        part = name
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if word {
            if part == "t" && hasRun {
                bytes += string.utf8.count
                guard bytes <= 300_000 else { parser.abortParsing(); return }
                run.text += string
            }
        } else if part == "f" { formula += string }
        else if part == "v" || part == "t" { current += string }
    }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        part = ""
        if word {
            if name == "r", hasRun { paragraph.runs.append(run); hasRun = false }
            if name == "p" {
                if paragraph.runs.isEmpty { paragraph.runs.append(OfficeRun()) }
                document.append(paragraph)
            }
            return
        }
        if shared && name == "si" { strings.append(current) }
        if name == "c", let index = position {
            if type == "s" {
                guard let id = Int(current), strings.indices.contains(id) else { parser.abortParsing(); return }
                current = strings[id]
            }
            if !formula.isEmpty { current = "=" + formula }
            else if ["s", "str", "inlineStr"].contains(type) { page.literal.insert(index) }
            bytes += current.utf8.count
            guard bytes <= 300_000 else { parser.abortParsing(); return }
            page.cells[index] = current
            position = nil
        }
    }
}

// Resolve actual workbook order instead of assuming sequential sheet IDs.
// Only exact in-memory worksheet members are accepted. Never follow a URL.
private final class WorkbookMap: NSObject, XMLParserDelegate {
    private var references: [(name: String, id: String)] = []
    private var paths: [String: String] = [:]
    private var relationships = false
    private var tooMany = false

    func resolve(_ data: Data) throws -> [(String, String)] {
        let book = try OfficePackage.member("xl/workbook.xml", in: data)
        let links = try OfficePackage.member("xl/_rels/workbook.xml.rels", in: data)
        if book == nil && links == nil { return [("Compass", "xl/worksheets/sheet1.xml")] }
        guard let book, let links else { throw OfficeIssue.incompatible }
        try parse(book)
        guard !references.isEmpty else { throw OfficeIssue.incompatible }
        relationships = true
        try parse(links)
        var used = Set<String>()
        return try references.map { item in
            guard let path = paths[item.id], used.insert(path).inserted else { throw OfficeIssue.incompatible }
            return (item.name, path)
        }
    }

    private func parse(_ data: Data) throws {
        guard let raw = String(data: data, encoding: .utf8), !raw.contains("<!"), !raw.contains("\u{0}") else {
            throw OfficeIssue.incompatible
        }
        let parser = XMLParser(data: data)
        parser.shouldResolveExternalEntities = false
        parser.delegate = self
        let success = parser.parse()
        guard !tooMany else { throw OfficeIssue.tooLarge }
        guard success, parser.parserError == nil else { throw OfficeIssue.incompatible }
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String:String]) {
        let element = name.split(separator: ":").last
        if !relationships && element == "sheet" {
            guard references.count < OfficeSheet.maximumSheets else { tooMany = true; parser.abortParsing(); return }
            guard let title = attributes["name"], OfficeSheet.validName(title),
                  (attributes["state"] ?? "visible") == "visible",
                  let id = attributes.first(where: { $0.key.hasSuffix(":id") })?.value, !id.isEmpty,
                  !references.contains(where: { $0.name.lowercased() == title.lowercased() || $0.id == id })
            else { parser.abortParsing(); return }
            references.append((title, id))
        } else if relationships && element == "Relationship" {
            guard let id = attributes["Id"], references.contains(where: { $0.id == id }) else { return }
            guard paths[id] == nil, (attributes["TargetMode"] ?? "Internal") == "Internal",
                  attributes["Type"]?.hasSuffix("/worksheet") == true,
                  let target = attributes["Target"],
                  target.range(of: #"^(/xl/)?worksheets/[a-zA-Z0-9_-]+\.xml$"#, options: .regularExpression) != nil
            else { parser.abortParsing(); return }
            paths[id] = target.hasPrefix("/") ? String(target.dropFirst()) : "xl/" + target
        }
    }
}
