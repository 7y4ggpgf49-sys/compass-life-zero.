import Foundation

enum OfficeXML {
    static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
    static func export(text: String, sheet: OfficeSheet, word: Bool) throws -> Data {
        try export(text: text, sheets: [sheet], word: word)
    }

    static func export(text: String, sheets: [OfficeSheet], word: Bool, formatTitle: Bool = false) throws -> Data {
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
        if word {
            let paragraphs = text.components(separatedBy: "\n").enumerated().map { index, line in
                let style = index == 0 && formatTitle ? #"<w:rPr><w:b/><w:sz w:val="36"/></w:rPr>"# : ""
                return "<w:p><w:r>" + style + "<w:t xml:space=\"preserve\">" + escape(line) + "</w:t></w:r></w:p>"
            }.joined()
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
            guard check.text == text else { throw OfficeIssue.incompatible }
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
    private var seen = Set<Int>()
    private var position: Int?, type = "", current = "", part = "", formula = ""
    private var shared = false, word = false, paragraphs = 0, bytes = 0
    func read(_ data: Data, word: Bool) throws {
        guard data.count <= 5_000_000 else { throw OfficeIssue.tooLarge }
        self.word = word
        sheets = []; strings = []; text = ""; bytes = 0; paragraphs = 0; shared = false
        if word {
            guard let xml = try OfficePackage.member("word/document.xml", in: data) else { throw OfficeIssue.incompatible }
            try parse(xml)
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
        if word && name == "p" {
            if paragraphs > 0 { text += "\n" }
            paragraphs += 1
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
            if part == "t" { text += string }
        } else if part == "f" { formula += string }
        else if part == "v" || part == "t" { current += string }
    }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        part = ""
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
