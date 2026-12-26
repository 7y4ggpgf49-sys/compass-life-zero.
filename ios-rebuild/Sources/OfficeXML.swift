import Foundation

enum OfficeXML {
    static func escape(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }
    static func export(text: String, sheet: OfficeSheet, word: Bool) throws -> Data {
        let rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let main = word ? "word/document.xml" : "xl/workbook.xml"
        let family = word ? "wordprocessingml.document" : "spreadsheetml.sheet"
        let mime = "application/vnd.openxmlformats-officedocument."
        let sheetType = word ? "" : #"<Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>"#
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
            let paragraphs = text.components(separatedBy: "\n").map {
                "<w:p><w:r><w:t xml:space=\"preserve\">" + escape($0) + "</w:t></w:r></w:p>"
            }.joined()
            files.append((main, """
            <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>\(paragraphs)</w:body></w:document>
            """))
        } else {
            let ns = "http://schemas.openxmlformats.org/spreadsheetml/2006/main"
            files.append((main, """
            <workbook xmlns="\(ns)" xmlns:r="\(rel)"><sheets><sheet name="Compass" sheetId="1" r:id="rId1"/></sheets></workbook>
            """))
            files.append(("xl/_rels/workbook.xml.rels", relationships("worksheet", "worksheets/sheet1.xml")))
            var xml = "<worksheet xmlns=\"\(ns)\"><sheetData>"
            for row in 0..<50 {
                xml += "<row r=\"\(row+1)\">"
                for i in row*8..<(row*8+8) where !sheet.cells[i].isEmpty {
                    let raw = sheet.cells[i]
                    xml += "<c r=\"\(OfficeSheet.address(i))\""
                    if raw.hasPrefix("=") {
                        let result = try sheet.evaluate(i)
                        xml += "><f>\(escape(String(raw.dropFirst()).uppercased()))</f><v>\(result)</v></c>"
                    } else if let n = Double(raw), n.isFinite {
                        xml += "><v>\(n)</v></c>"
                    } else {
                        xml += " t=\"inlineStr\"><is><t xml:space=\"preserve\">\(escape(raw))</t></is></c>"
                    }
                }
                xml += "</row>"
            }
            files.append(("xl/worksheets/sheet1.xml",xml + "</sheetData></worksheet>"))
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
        return OfficePackage.pack(files)
    }
}

final class OfficeReader: NSObject, XMLParserDelegate {
    var sheet = OfficeSheet(), text = "", strings = [String]()
    private var position: Int?, type = "", current = "", part = "", formula = ""
    private var shared = false, word = false, paragraphs = 0, bytes = 0
    func read(_ data: Data, word: Bool) throws {
        self.word = word
        if !word, let list = try OfficePackage.member("xl/sharedStrings.xml", in: data) {
            shared = true
            try parse(list)
            shared = false
        }
        let path = word ? "word/document.xml" : "xl/worksheets/sheet1.xml"
        guard let xml = try OfficePackage.member(path, in: data) else { throw OfficeIssue.incompatible }
        try parse(xml)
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
            if position == nil { parser.abortParsing() }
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
            bytes += current.utf8.count
            guard bytes <= 300_000 else { parser.abortParsing(); return }
            sheet.cells[index] = current
            position = nil
        }
    }
}
