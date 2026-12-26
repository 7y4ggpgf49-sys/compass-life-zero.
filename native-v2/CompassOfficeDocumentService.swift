import Foundation
import ZIPFoundation

enum CompassOfficeDocumentService {
    enum OfficeError: Error {
        case invalidArchive
        case missingDocument
        case invalidXML
        case fileTooLarge
        case unsupportedFormat
    }

    static func importDOCX(_ data: Data) throws -> String {
        guard data.count <= 20 * 1024 * 1024 else { throw OfficeError.fileTooLarge }
        let workspace = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: workspace) }
        let archiveURL = workspace.appendingPathComponent("source.docx")
        try data.write(to: archiveURL, options: .atomic)
        guard let archive = Archive(url: archiveURL, accessMode: .read),
              let entry = archive["word/document.xml"] else {
            throw OfficeError.missingDocument
        }
        guard entry.uncompressedSize <= 20 * 1024 * 1024 else { throw OfficeError.fileTooLarge }
        let xmlURL = workspace.appendingPathComponent("document.xml")
        try archive.extract(entry, to: xmlURL)
        let xml = try Data(contentsOf: xmlURL)
        guard xml.count <= 20 * 1024 * 1024 else { throw OfficeError.fileTooLarge }
        let reader = CompassWordXMLReader()
        let parser = XMLParser(data: xml)
        parser.delegate = reader
        guard parser.parse(), !reader.output.isEmpty else { throw OfficeError.invalidXML }
        return String(reader.output.prefix(1_000_000))
    }

    static func exportDOCX(_ text: String) throws -> Data {
        guard text.utf8.count <= 1_000_000 else { throw OfficeError.fileTooLarge }
        let workspace = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: workspace) }
        try makeDirectory(workspace, path: "word/_rels")
        try makeDirectory(workspace, path: "_rels")
        let paragraphs = text.components(separatedBy: .newlines).map { line -> String in
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            let style: String?
            let value: String
            if trimmed.hasPrefix("## ") {
                style = "Heading2"
                value = String(trimmed.dropFirst(3))
            } else if trimmed.hasPrefix("# ") {
                style = "Heading1"
                value = String(trimmed.dropFirst(2))
            } else if trimmed.hasPrefix("- ") {
                style = "ListParagraph"
                value = String(trimmed.dropFirst(2))
            } else {
                style = nil
                value = line
            }
            let properties = style.map { "<w:pPr><w:pStyle w:val=\"\($0)\"/></w:pPr>" } ?? ""
            return "<w:p>\(properties)<w:r><w:t xml:space=\"preserve\">\(escapeXML(value))</w:t></w:r></w:p>"
        }.joined()
        let document = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:body>\(paragraphs)<w:sectPr/></w:body></w:document>
        """
        let types = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/word/document.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.document.main+xml"/><Override PartName="/word/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.wordprocessingml.styles+xml"/></Types>
        """
        let relationships = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="word/document.xml"/></Relationships>
        """
        let documentRelationships = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rIdStyles" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>
        """
        let styles = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <w:styles xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"><w:style w:type="paragraph" w:styleId="Normal"><w:name w:val="Normal"/></w:style><w:style w:type="paragraph" w:styleId="Heading1"><w:name w:val="heading 1"/><w:basedOn w:val="Normal"/><w:rPr><w:b/><w:sz w:val="32"/></w:rPr></w:style><w:style w:type="paragraph" w:styleId="Heading2"><w:name w:val="heading 2"/><w:basedOn w:val="Normal"/><w:rPr><w:b/><w:sz w:val="26"/></w:rPr></w:style><w:style w:type="paragraph" w:styleId="ListParagraph"><w:name w:val="List Paragraph"/><w:basedOn w:val="Normal"/></w:style></w:styles>
        """
        try write(workspace, path: "[Content_Types].xml", content: types)
        try write(workspace, path: "_rels/.rels", content: relationships)
        try write(workspace, path: "word/document.xml", content: document)
        try write(workspace, path: "word/_rels/document.xml.rels", content: documentRelationships)
        try write(workspace, path: "word/styles.xml", content: styles)
        return try zipWorkspace(workspace, filename: "export.docx")
    }

    static func importXLSX(_ data: Data) throws -> String {
        guard data.count <= 20 * 1024 * 1024 else { throw OfficeError.fileTooLarge }
        let workspace = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: workspace) }
        let archiveURL = workspace.appendingPathComponent("source.xlsx")
        try data.write(to: archiveURL, options: .atomic)
        guard let archive = Archive(url: archiveURL, accessMode: .read),
              let sheet = archive["xl/worksheets/sheet1.xml"] else {
            throw OfficeError.missingDocument
        }
        guard sheet.uncompressedSize <= 20 * 1024 * 1024 else { throw OfficeError.fileTooLarge }
        let sheetURL = workspace.appendingPathComponent("sheet1.xml")
        try archive.extract(sheet, to: sheetURL)
        guard (try Data(contentsOf: sheetURL)).count <= 20 * 1024 * 1024 else { throw OfficeError.fileTooLarge }
        var shared: [String] = []
        if let sharedEntry = archive["xl/sharedStrings.xml"] {
            guard sharedEntry.uncompressedSize <= 20 * 1024 * 1024 else { throw OfficeError.fileTooLarge }
            let sharedURL = workspace.appendingPathComponent("sharedStrings.xml")
            try archive.extract(sharedEntry, to: sharedURL)
            guard (try Data(contentsOf: sharedURL)).count <= 20 * 1024 * 1024 else { throw OfficeError.fileTooLarge }
            let reader = CompassSharedStringsXMLReader()
            let parser = XMLParser(data: try Data(contentsOf: sharedURL))
            parser.delegate = reader
            guard parser.parse() else { throw OfficeError.invalidXML }
            shared = reader.values
        }
        let reader = CompassSheetXMLReader(sharedStrings: shared)
        let parser = XMLParser(data: try Data(contentsOf: sheetURL))
        parser.delegate = reader
        guard parser.parse() else { throw OfficeError.invalidXML }
        return String(reader.rows.map { $0.joined(separator: "\t") }.joined(separator: "\n").prefix(1_000_000))
    }

    static func exportXLSX(_ text: String) throws -> Data {
        guard text.utf8.count <= 1_000_000 else { throw OfficeError.fileTooLarge }
        let workspace = try makeWorkspace()
        defer { try? FileManager.default.removeItem(at: workspace) }
        try makeDirectory(workspace, path: "xl/worksheets")
        try makeDirectory(workspace, path: "xl/_rels")
        try makeDirectory(workspace, path: "_rels")
        let rows = text.components(separatedBy: .newlines)
        var sheetRows = ""
        for (rowIndex, line) in rows.enumerated() {
            let cells = line.components(separatedBy: "\t")
            var cellXML = ""
            for (columnIndex, value) in cells.enumerated() {
                let reference = "\(columnName(columnIndex + 1))\(rowIndex + 1)"
                cellXML += "<c r=\"\(reference)\" t=\"inlineStr\"><is><t xml:space=\"preserve\">\(escapeXML(value))</t></is></c>"
            }
            sheetRows += "<row r=\"\(rowIndex + 1)\">\(cellXML)</row>"
        }
        let sheet = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main"><sheetData>\(sheetRows)</sheetData></worksheet>
        """
        let workbook = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets><sheet name="Compass" sheetId="1" r:id="rId1"/></sheets></workbook>
        """
        let rootRelationships = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>
        """
        let workbookRelationships = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships"><Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet1.xml"/></Relationships>
        """
        let types = """
        <?xml version="1.0" encoding="UTF-8" standalone="yes"?>
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types"><Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/><Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/><Override PartName="/xl/worksheets/sheet1.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/></Types>
        """
        try write(workspace, path: "[Content_Types].xml", content: types)
        try write(workspace, path: "_rels/.rels", content: rootRelationships)
        try write(workspace, path: "xl/workbook.xml", content: workbook)
        try write(workspace, path: "xl/_rels/workbook.xml.rels", content: workbookRelationships)
        try write(workspace, path: "xl/worksheets/sheet1.xml", content: sheet)
        return try zipWorkspace(workspace, filename: "export.xlsx")
    }

    private static func makeWorkspace() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("CompassOffice-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private static func makeDirectory(_ root: URL, path: String) throws {
        try FileManager.default.createDirectory(at: root.appendingPathComponent(path), withIntermediateDirectories: true)
    }

    private static func write(_ root: URL, path: String, content: String) throws {
        try Data(content.utf8).write(to: root.appendingPathComponent(path), options: .atomic)
    }

    private static func zipWorkspace(_ root: URL, filename: String) throws -> Data {
        let archiveURL = root.appendingPathComponent(filename)
        guard let archive = Archive(url: archiveURL, accessMode: .create) else { throw OfficeError.invalidArchive }
        let files = [
            "[Content_Types].xml", "_rels/.rels", "word/document.xml", "word/_rels/document.xml.rels", "word/styles.xml",
            "xl/workbook.xml", "xl/_rels/workbook.xml.rels", "xl/worksheets/sheet1.xml"
        ]
        for file in files {
            let source = root.appendingPathComponent(file)
            if FileManager.default.fileExists(atPath: source.path) {
                try archive.addEntry(with: file, relativeTo: root, compressionMethod: .deflate)
            }
        }
        let data = try Data(contentsOf: archiveURL)
        guard data.count <= 20 * 1024 * 1024 else { throw OfficeError.fileTooLarge }
        return data
    }

    private static func escapeXML(_ value: String) -> String {
        value.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
            .replacingOccurrences(of: "\"", with: "&quot;")
            .replacingOccurrences(of: "'", with: "&apos;")
    }

    private static func columnName(_ number: Int) -> String {
        var value = number
        var result = ""
        while value > 0 {
            let remainder = (value - 1) % 26
            result = String(UnicodeScalar(65 + remainder)!) + result
            value = (value - 1) / 26
        }
        return result
    }
}

private final class CompassWordXMLReader: NSObject, XMLParserDelegate {
    private var captureText = false
    private var current = ""
    private var paragraph = ""
    private var paragraphStyle = ""
    private(set) var output = ""

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        let name = elementName.split(separator: ":").last.map(String.init) ?? elementName
        if name == "p" { paragraph = ""; paragraphStyle = "" }
        if name == "pStyle" { paragraphStyle = attributeDict["w:val"] ?? attributeDict["val"] ?? "" }
        if name == "t" { captureText = true; current = "" }
        if name == "tab" { paragraph += "\t" }
        if name == "br" { paragraph += "\n" }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if captureText { current += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        let name = elementName.split(separator: ":").last.map(String.init) ?? elementName
        if name == "t" {
            paragraph += current
            current = ""
            captureText = false
        }
        if name == "p" {
            if paragraphStyle == "Heading1" { output += "# " }
            if paragraphStyle == "Heading2" { output += "## " }
            if paragraphStyle == "ListParagraph" { output += "- " }
            output += paragraph + "\n"
        }
    }
}

private final class CompassSharedStringsXMLReader: NSObject, XMLParserDelegate {
    private var inString = false
    private var captureText = false
    private var currentText = ""
    private(set) var values: [String] = []

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        let name = elementName.split(separator: ":").last.map(String.init) ?? elementName
        if name == "si" { inString = true; currentText = "" }
        if name == "t" && inString { captureText = true }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if captureText { currentText += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        let name = elementName.split(separator: ":").last.map(String.init) ?? elementName
        if name == "t" { captureText = false }
        if name == "si" { values.append(currentText); inString = false }
    }
}

private final class CompassSheetXMLReader: NSObject, XMLParserDelegate {
    private let sharedStrings: [String]
    private var row: [Int: String] = [:]
    private var rowsByIndex: [(Int, [Int: String])] = []
    private var rowNumber = 0
    private var cellColumn = 0
    private var cellType = ""
    private var capture: String?
    private var capturedValue = ""
    private(set) var rows: [[String]] = []

    init(sharedStrings: [String]) { self.sharedStrings = sharedStrings }

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        let name = elementName.split(separator: ":").last.map(String.init) ?? elementName
        if name == "row" {
            row = [:]
            rowNumber = Int(attributeDict["r"] ?? "") ?? (rowsByIndex.count + 1)
        }
        if name == "c" {
            cellColumn = Self.columnIndex(attributeDict["r"] ?? "A1")
            cellType = attributeDict["t"] ?? ""
            capturedValue = ""
        }
        if name == "v" || (name == "t" && cellType == "inlineStr") {
            capture = name
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if capture != nil { capturedValue += string }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName qName: String?) {
        let name = elementName.split(separator: ":").last.map(String.init) ?? elementName
        if name == "v" || name == "t" { capture = nil }
        if name == "c" {
            let value: String
            if cellType == "s", let index = Int(capturedValue), sharedStrings.indices.contains(index) {
                value = sharedStrings[index]
            } else {
                value = capturedValue
            }
            row[cellColumn] = value
        }
        if name == "row" { rowsByIndex.append((rowNumber, row)) }
    }

    func parserDidEndDocument(_ parser: XMLParser) {
        rows = rowsByIndex.sorted { $0.0 < $1.0 }.map { pair in
            let cells = pair.1
            guard let maxColumn = cells.keys.max() else { return [] }
            return (1...maxColumn).map { cells[$0] ?? "" }
        }
    }

    private static func columnIndex(_ reference: String) -> Int {
        let letters = reference.prefix { $0.isLetter }
        return letters.reduce(0) { partial, character in
            partial * 26 + Int(character.uppercased().unicodeScalars.first?.value ?? 64) - 64
        }
    }
}
