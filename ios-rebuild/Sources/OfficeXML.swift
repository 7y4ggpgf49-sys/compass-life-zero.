import Foundation

struct OfficeRun: Codable, Equatable, Sendable {
    var text = ""
    var bold = false
    var italic = false
    var underline = false
    var strike = false
    var halfPoints: Int?
    var color: String?
    var font: String?
    var highlight = ""
    var baseline = ""
    var link = ""
    static let highlights = ["yellow","green","cyan","magenta","lightGray","darkYellow"]
    static func validLink(_ value:String) -> Bool {
        guard value.utf8.count <= 1500, !value.contains(where: \.isWhitespace),
              let url = URL(string:value),url.scheme?.lowercased() == "https",
              let host = url.host, !host.isEmpty, url.user == nil, url.password == nil else { return false }
        return true
    }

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
        if !highlight.isEmpty {
            guard Self.highlights.contains(highlight) else { throw OfficeIssue.incompatible }
            attributes += "<w:highlight w:val=\"\(highlight)\"/>"
        }
        if underline { attributes += "<w:u w:val=\"single\"/>" }
        if !baseline.isEmpty {
            guard ["superscript","subscript"].contains(baseline) else { throw OfficeIssue.incompatible }
            attributes += "<w:vertAlign w:val=\"\(baseline)\"/>"
        }
        let wrap = "</w:t><w:br/><w:t xml:space=\"preserve\">"
        let escaped = OfficeXML.escape(text).replacingOccurrences(of: "\n", with: wrap)
            .replacingOccurrences(of: "\t", with: "</w:t><w:tab/><w:t xml:space=\"preserve\">")
        return "<w:r><w:rPr>\(attributes)</w:rPr><w:t xml:space=\"preserve\">\(escaped)</w:t></w:r>"
    }
}

struct WordLayout: Codable, Equatable, Sendable {
    var paper = "Letter"
    var landscape = false
    var margin = 1440
    var columns = 1
    var header = ""
    var footer = ""
    var pageNumbers = false

    var runningParts: [String] {
        (header.isEmpty ? [] : ["header"]) + (footer.isEmpty && !pageNumbers ? [] : ["footer"])
    }

    func runningXML(_ kind: String) throws -> String {
        let isTop = kind == "header"
        let tag = isTop ? "hdr" : "ftr"
        let label = isTop ? header : footer
        guard label.utf8.count <= 1024 else { throw OfficeIssue.tooLarge }
        let text = try OfficeRun(text:label, bold:isTop, halfPoints:20, color:"344761").xml()
        let field = !isTop && pageNumbers
            ? #"<w:fldSimple w:instr="PAGE"><w:r><w:t>1</w:t></w:r></w:fldSimple>"# : ""
        let gap = !field.isEmpty ? "<w:r><w:tab/></w:r>" : ""
        return """
        <w:\(tag) xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main">
        <w:p><w:pPr><w:tabs><w:tab w:val="right" w:pos="\(page.width-2*margin)"/></w:tabs></w:pPr>\(text)\(gap)\(field)</w:p></w:\(tag)>
        """
    }
    var page: (width:Int,height:Int) {
        let dimensions = paper == "A4" ? (11906,16838) : (12240,15840)
        return landscape ? (dimensions.1,dimensions.0) : dimensions
    }
    var bodyWidth: Int { (page.width - margin*2 - (columns-1)*720) / columns }
    func xml() throws -> String {
        guard ["Letter","A4"].contains(paper), [1,2].contains(columns), (360...2880).contains(margin)
        else { throw OfficeIssue.incompatible }
        let references = runningParts.map {
            "<w:\($0)Reference w:type=\"default\" r:id=\"rId\($0)\"/>"
        }.joined()
        return """
        <w:sectPr>\(references)<w:pgSz w:w="\(page.width)" w:h="\(page.height)" w:orient="\(landscape ? "landscape" : "portrait")"/>
        <w:pgMar w:top="\(margin)" w:bottom="\(margin)" w:left="\(margin)" w:right="\(margin)" w:header="360" w:footer="360" w:gutter="0"/>
        <w:cols w:num="\(columns)" w:space="720"/></w:sectPr>
        """
    }
}

struct WordImage: Codable, Equatable, Sendable {
    let bytes: Data
    let ext: String
    var caption: String
    var width: Int
    var height: Int

    init(bytes:Data, caption:String, width:Int, height:Int) throws {
        guard bytes.count <= 1_500_000, width > 0, height > 0,
              width <= 32_000_000, height <= 32_000_000, caption.utf8.count <= 500,
              !caption.contains(where:{ $0.isNewline || $0 == "\t" }) else { throw OfficeIssue.tooLarge }
        if bytes.starts(with:[0xff,0xd8,0xff]) { ext = "jpg" }
        else if bytes.starts(with:[137,80,78,71,13,10,26,10]) { ext = "png" }
        else { throw OfficeIssue.incompatible }
        self.bytes = bytes; self.caption = caption; self.width = width; self.height = height
    }

    func scaled(to layout:WordLayout) -> Self {
        var copy = self
        let maxWidth = layout.bodyWidth * 635
        let maxHeight = (layout.page.height - layout.margin * 2 - 360) * 635
        let ratio = min(1.0,Double(maxWidth)/Double(width),Double(maxHeight)/Double(height))
        copy.width = max(1,Int(Double(width)*ratio))
        copy.height = max(1,Int(Double(height)*ratio))
        return copy
    }

    func drawing(_ number:Int) -> String {
        let alt = OfficeXML.escape(caption).replacingOccurrences(of:"\"",with:"&quot;")
        return """
        <w:r><w:drawing><wp:inline distT="0" distB="0" distL="0" distR="0">
        <wp:extent cx="\(width)" cy="\(height)"/><wp:docPr id="\(number)" name="Picture \(number)" descr="\(alt)"/>
        <wp:cNvGraphicFramePr><a:graphicFrameLocks noChangeAspect="1"/></wp:cNvGraphicFramePr>
        <a:graphic><a:graphicData uri="http://schemas.openxmlformats.org/drawingml/2006/picture">
        <pic:pic><pic:nvPicPr><pic:cNvPr id="\(number)" name="image\(number).\(ext)"/><pic:cNvPicPr/></pic:nvPicPr>
        <pic:blipFill><a:blip r:embed="rId\(number)"/><a:stretch><a:fillRect/></a:stretch></pic:blipFill>
        <pic:spPr><a:xfrm><a:off x="0" y="0"/><a:ext cx="\(width)" cy="\(height)"/></a:xfrm>
        <a:prstGeom prst="rect"><a:avLst/></a:prstGeom></pic:spPr></pic:pic>
        </a:graphicData></a:graphic></wp:inline></w:drawing></w:r>
        """
    }
}

// Only local package parts are resolved. External links are never fetched.
private final class RunningPartReader: NSObject, XMLParserDelegate {
    var text = ""
    var hasPageNumber = false
    private var inText = false
    private var inField = false

    func read(_ data: Data) throws {
        guard data.count <= 100_000, let raw = String(data:data,encoding:.utf8),
              !raw.contains("<!"), !raw.contains("\u{0}") else { throw OfficeIssue.incompatible }
        let parser = XMLParser(data:data)
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        parser.delegate = self
        guard parser.parse(), parser.parserError == nil else { throw OfficeIssue.incompatible }
    }

    func parser(_ parser:XMLParser,didStartElement name:String,namespaceURI:String?,qualifiedName:String?,attributes:[String:String]) {
        switch name {
        case "fldSimple":
            inField = true
            let instruction = attributes["w:instr"] ?? attributes["instr"] ?? ""
            if instruction.split(whereSeparator: { $0.isWhitespace }).first?.uppercased() == "PAGE" { hasPageNumber = true }
        case "t": inText = !inField
        case "br": if !inField { text.append("\n") }
        default: break
        }
    }
    func parser(_ parser:XMLParser,foundCharacters string:String) {
        if inText { text += string }
    }
    func parser(_ parser:XMLParser,didEndElement name:String,namespaceURI:String?,qualifiedName:String?) {
        if name == "t" { inText = false }
        if name == "fldSimple" { inField = false }
    }
}

private final class WordMedia: NSObject, XMLParserDelegate {
    private(set) var links = [String:String]()
    private var paths = [String:String]()
    private var package = Data()
    private var total = 0
    private var count = 0

    func prepare(_ data:Data) throws {
        package = data
        guard let rels = try OfficePackage.member("word/_rels/document.xml.rels",in:data) else { return }
        guard let raw = String(data:rels,encoding:.utf8), !raw.contains("<!"), !raw.contains("\u{0}") else { throw OfficeIssue.incompatible }
        let parser = XMLParser(data:rels)
        parser.delegate = self
        parser.shouldResolveExternalEntities = false
        guard parser.parse(), parser.parserError == nil else { throw OfficeIssue.incompatible }
    }
    func parser(_ parser:XMLParser,didStartElement name:String,namespaceURI:String?,qualifiedName:String?,attributes:[String:String]) {
        if name.split(separator:":").last == "Relationship",
           attributes["Type"]?.hasSuffix("/hyperlink") == true,
           attributes["TargetMode"] == "External", let id = attributes["Id"],
           let target = attributes["Target"], OfficeRun.validLink(target) {
            guard links[id] == nil else { parser.abortParsing(); return }
            links[id] = target
            return
        }
        guard name.split(separator:":").last == "Relationship",
              let kind = attributes["Type"]?.split(separator:"/").last, ["header","footer","image"].contains(String(kind)),
              (attributes["TargetMode"] ?? "Internal") == "Internal",
              let id = attributes["Id"], let path = attributes["Target"] else { return }
        if kind != "image" {
            guard path.range(of:"^(/word/)?\(kind)[0-9]+\\.xml$",options:.regularExpression) != nil,
                  paths[id] == nil else { return }
            paths[id] = path.hasPrefix("/") ? String(path.dropFirst()) : "word/" + path
            return
        }
        guard path.range(of:#"^(/word/)?media/[a-zA-Z0-9_-]+\.(jpeg|jpg|png)$"#,options:[.regularExpression,.caseInsensitive]) != nil
        else { return }
        guard paths[id] == nil else { parser.abortParsing(); return }
        paths[id] = path.hasPrefix("/") ? String(path.dropFirst()) : "word/" + path
    }
    func running(_ id:String,kind:String) throws -> RunningPartReader {
        guard let path = paths[id], path.hasPrefix("word/" + kind),
              let data = try OfficePackage.member(path,in:package) else { throw OfficeIssue.incompatible }
        let result = RunningPartReader()
        try result.read(data)
        return result
    }
    func image(_ id:String,caption:String,width:Int,height:Int) throws -> WordImage {
        count += 1
        guard count <= 12, let path = paths[id], let bytes = try OfficePackage.member(path,in:package) else { throw OfficeIssue.incompatible }
        total += bytes.count
        guard total <= 4_000_000 else { throw OfficeIssue.tooLarge }
        return try WordImage(bytes:bytes,caption:caption,width:width,height:height)
    }
}

struct OfficeParagraph: Codable, Equatable, Sendable {
    var alignment = "left"
    var after: Int?
    var runs: [OfficeRun] = []
    var heading = 0
    var lineHeight: Int?
    var indent: Int?
    var pageBreakBefore = false
    var keepNext = false
    var keepLines = false
    var widowControl:Bool?
    var before:Int?
    var rightIndent:Int?
    var firstLine:Int?
    var table: [[String]]?
    var headerRow = false
    var banded = false
    var keepRows = false
    // Eight slots per row, including the blank cells covered by a merged area.
    var spans = [Int:Int]()
    var down = Set<Int>()
    static let fills = ["E6EFF8","FFF2CC","DCFCE7","FFE5E5"]
    var callout = ""
    var image: WordImage?
    var text: String {
        if let table { return table.map { $0.joined(separator:"\t") }.joined(separator:"\n") }
        return runs.map(\.text).joined()
    }

    // Merge only explicit tokens. A template token must fit within one text run or table cell.
    static func merge(_ items:[Self], field:String, value:String) throws -> ([Self],Int) {
        guard !field.isEmpty, field.count <= 48, field.allSatisfy({$0.isLetter || $0.isNumber || $0 == "_"}),
              value.utf8.count <= 2048 else { throw OfficeIssue.incompatible }
        let marker = "{{" + field + "}}"
        var count = 0, bytes = 0
        func fill(_ source:String) throws -> String {
            let pieces = source.components(separatedBy:marker)
            bytes += source.utf8.count + (pieces.count-1) * (value.utf8.count-marker.utf8.count)
            guard bytes <= 300_000 else { throw OfficeIssue.tooLarge }
            count += pieces.count-1
            return pieces.joined(separator:value)
        }
        var result = items
        for i in result.indices {
            if let table = result[i].table {
                result[i].table = try table.map { try $0.map(fill) }
            } else {
                for j in result[i].runs.indices {
                    let text = result[i].runs[j].text
                    result[i].runs[j].text = try fill(text)
                }
            }
        }
        return (result,count)
    }

    // A combined document keeps the template intact. CSV cells are data, never formulas or new tokens.
    static func letters(_ template:[Self],csv:Data) throws -> (blocks:[Self],count:Int) {
        guard !template.isEmpty, csv.count <= 300_000,
              template.map(\.text).joined(separator:"\n").utf8.count <= 300_000 else { throw OfficeIssue.tooLarge }
        let sheet = try OfficeSheet.csv(csv)
        guard sheet.cells.dropFirst(OfficeSheet.width * 100).allSatisfy(\.isEmpty) else { throw OfficeIssue.tooLarge }
        let fields = sheet.cells.prefix(OfficeSheet.width).map { $0.trimmingCharacters(in:.whitespacesAndNewlines) }
        let names = fields.filter { !$0.isEmpty }
        guard !names.isEmpty, Set(names).count == names.count else { throw OfficeIssue.incompatible }
        var result = [Self](), letters = 0, size = 0
        for row in 1..<100 {
            let values = Array(sheet.cells[(row*OfficeSheet.width)..<((row+1)*OfficeSheet.width)])
            if values.allSatisfy(\.isEmpty) { continue }
            var body = template
            var substitutions = 0
            for (column,key) in fields.enumerated() {
                let value = values[column]
                guard !value.contains("{"), !value.contains("}"), !value.contains("\r") else { throw OfficeIssue.incompatible }
                if key.isEmpty {
                    guard value.isEmpty else { throw OfficeIssue.incompatible }
                    continue
                }
                let (updated,count) = try merge(body,field:key,value:value)
                body = updated
                substitutions += count
            }
            guard substitutions > 0, !body.contains(where:{ $0.text.contains("{{") || $0.text.contains("}}") })
            else { throw OfficeIssue.incompatible }
            if letters > 0 {
                if body[0].table != nil { body.insert(Self(runs:[OfficeRun()],pageBreakBefore:true),at:0) }
                else { body[0].pageBreakBefore = true }
            }
            size += body.map(\.text).joined(separator:"\n").utf8.count + (letters == 0 ? 0 : 1)
            guard size <= 300_000, result.count + body.count <= 5000 else { throw OfficeIssue.tooLarge }
            result.append(contentsOf:body)
            letters += 1
        }
        guard letters > 0 else { throw OfficeIssue.incompatible }
        return (result,letters)
    }

    var merged: Bool { !spans.isEmpty || !down.isEmpty }

    func covered(_ key:Int) -> Bool {
        if down.contains(key) { return true }
        for previous in (key / 8 * 8)..<key where previous + (spans[previous] ?? 1) > key { return true }
        return false
    }

    func canMerge(_ key:Int, vertically:Bool) -> Bool {
        guard let table, key >= 0, key < table.count*8, !covered(key) else { return false }
        let target = key + (vertically ? 8 : spans[key] ?? 1)
        guard table.indices.contains(target/8), table[target/8].indices.contains(target%8),
              table[target/8][target%8].isEmpty, !covered(target), spans[target] == nil,
              !down.contains(target+8), !down.contains(key+8) else { return false }
        if vertically { return spans[key] == nil && (!headerRow || key >= 8) }
        return key/8 == target/8
    }

    mutating func mergeCell(_ key:Int, vertically:Bool) {
        guard canMerge(key,vertically:vertically) else { return }
        if vertically { down.insert(key+8) }
        else { spans[key] = (spans[key] ?? 1) + 1 }
    }

    private func tableXML(_ rows:[[String]],width:Int) throws -> String {
        guard !rows.isEmpty, rows.count <= 50, let columns = rows.first?.count, (1...8).contains(columns),
              rows.allSatisfy({$0.count == columns}), image == nil, runs.isEmpty else { throw OfficeIssue.incompatible }
        for key in Set(spans.keys).union(down) {
            guard key >= 0, key < rows.count*8, key%8 < columns else { throw OfficeIssue.incompatible }
            if let span = spans[key] {
                guard (2...8).contains(span), key%8 + span <= columns else { throw OfficeIssue.incompatible }
                for k in (key+1)..<(key+span) where spans[k] != nil || down.contains(k) { throw OfficeIssue.incompatible }
            }
            if down.contains(key) {
                guard key >= 8, (spans[key] ?? 1) == (spans[key-8] ?? 1),
                      !covered(key-8) || down.contains(key-8) else { throw OfficeIssue.incompatible }
            }
        }
        let colWidth = width / columns
        let edges = ["top","left","bottom","right","insideH","insideV"].map {
            "<w:\($0) w:val=\"single\" w:sz=\"6\" w:color=\"8494A8\"/>"
        }.joined()
        let grid = String(repeating:"<w:gridCol w:w=\"\(colWidth)\"/>",count:columns)
        let look = banded ? #"<w:tblLook w:noHBand="0" w:noVBand="1"/>"# : ""
        var xml = "<w:tbl><w:tblPr><w:tblW w:w=\"5000\" w:type=\"pct\"/><w:tblBorders>\(edges)</w:tblBorders>\(look)</w:tblPr><w:tblGrid>\(grid)</w:tblGrid>"
        for (i,row) in rows.enumerated() {
            let header = i == 0 && headerRow
            let rowProperties = (keepRows ? "<w:cantSplit/>" : "") + (header ? "<w:tblHeader/>" : "")
            xml += "<w:tr><w:trPr>\(rowProperties)</w:trPr>"
            for (j,cell) in row.enumerated() {
                let key = i*8+j
                if covered(key) {
                    guard cell.isEmpty else { throw OfficeIssue.incompatible }
                    if !down.contains(key) { continue }
                }
                let size = spans[key] ?? 1
                var joins = size > 1 ? "<w:gridSpan w:val=\"\(size)\"/>" : ""
                if down.contains(key) { joins += "<w:vMerge/>" }
                else if down.contains(key+8) { joins += "<w:vMerge w:val=\"restart\"/>" }
                let stripe = banded && i % 2 == 1 ? #"<w:shd w:val="clear" w:fill="E6EFF8"/>"# : ""
                let shade = header ? "<w:shd w:val=\"clear\" w:fill=\"183650\"/>" : stripe
                let run = OfficeRun(text:cell,bold:header,color:header ? "FFFFFF" : nil)
                xml += "<w:tc><w:tcPr><w:tcW w:w=\"\(colWidth * size)\" w:type=\"dxa\"/>\(joins)\(shade)</w:tcPr><w:p>\(try run.xml())</w:p></w:tc>"
            }
            xml += "</w:tr>"
        }
        return xml + "</w:tbl>"
    }

    static func plain(_ text: String, title: Bool) -> [Self] {
        text.components(separatedBy: "\n").enumerated().map { index, line in
            var run = OfficeRun(text: line)
            if title && index == 0 { run.bold = true; run.halfPoints = 36 }
            return Self(runs: [run])
        }
    }

    func xml(width:Int, imageID:Int, block:Int = 0) throws -> String {
        if let table { return try tableXML(table,width:width) }
        guard ["left","right","center","both"].contains(alignment), !runs.isEmpty || image != nil,
              (0...9).contains(heading) else { throw OfficeIssue.incompatible }
        var properties = ""
        if keepNext { properties += "<w:keepNext/>" }
        if keepLines { properties += "<w:keepLines/>" }
        if pageBreakBefore { properties += "<w:pageBreakBefore/>" }
        if let widowControl { properties += "<w:widowControl w:val=\"\(widowControl ? 1 : 0)\"/>" }
        if !callout.isEmpty {
            guard Self.fills.contains(callout) else { throw OfficeIssue.incompatible }
            properties += #"<w:pBdr><w:left w:val="single" w:sz="20" w:space="6" w:color="39557A"/></w:pBdr>"#
            properties += "<w:shd w:val=\"clear\" w:fill=\"\(callout)\"/>"
        }
        if lineHeight != nil || after != nil || before != nil {
            var spacing = ""
            if let before {
                guard (0...31680).contains(before) else { throw OfficeIssue.incompatible }
                spacing += " w:before=\"\(before)\""
            }
            if let after {
                guard (0...31680).contains(after) else { throw OfficeIssue.incompatible }
                spacing += " w:after=\"\(after)\""
            }
            if let lineHeight {
                guard (120...1200).contains(lineHeight) else { throw OfficeIssue.incompatible }
                spacing += " w:line=\"\(lineHeight)\" w:lineRule=\"auto\""
            }
            properties += "<w:spacing\(spacing)/>"
        }
        if indent != nil || rightIndent != nil || firstLine != nil {
            guard (0...2880).contains(indent ?? 0), (0...2880).contains(rightIndent ?? 0),
                  (-2880...2880).contains(firstLine ?? 0) else { throw OfficeIssue.incompatible }
            var attrs = ""
            if let indent { attrs += " w:left=\"\(indent)\"" }
            if let rightIndent { attrs += " w:right=\"\(rightIndent)\"" }
            if let firstLine {
                attrs += firstLine >= 0 ? " w:firstLine=\"\(firstLine)\"" : " w:hanging=\"\(-firstLine)\""
            }
            properties += "<w:ind\(attrs)/>"
        }
        properties += "<w:jc w:val=\"\(alignment)\"/>"
        if heading > 0 { properties += "<w:outlineLvl w:val=\"\(heading-1)\"/>" }
        let content = try runs.enumerated().map { number, run -> String in
            let piece = try run.xml()
            if run.link.isEmpty { return piece }
            return "<w:hyperlink r:id=\"link\(block)_\(number)\">\(piece)</w:hyperlink>"
        }.joined()
        let drawing = image?.drawing(imageID) ?? ""
        return "<w:p><w:pPr>\(properties)</w:pPr>\(drawing)\(content)</w:p>"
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

    static func export(text: String, sheets: [OfficeSheet], word: Bool, formatTitle: Bool = false, styled: [OfficeParagraph]? = nil, layout: WordLayout = WordLayout()) throws -> Data {
        if !word {
            guard !sheets.isEmpty, sheets.count <= OfficeSheet.maximumSheets,
                  sheets.reduce(0, { total, page in total + page.cells.reduce(0, { $0 + $1.utf8.count }) }) <= 300_000
            else { throw OfficeIssue.tooLarge }
            guard sheets.allSatisfy({ OfficeSheet.validName($0.name) && $0.cells.count == OfficeSheet.capacity }),
                  Set(sheets.map { $0.name.lowercased() }).count == sheets.count else { throw OfficeIssue.incompatible }
        }
        let rel = "http://schemas.openxmlformats.org/officeDocument/2006/relationships"
        let main = word ? "word/document.xml" : "xl/workbook.xml"
        let family = word ? "wordprocessingml.document" : "spreadsheetml.sheet"
        let mime = "application/vnd.openxmlformats-officedocument."
        let sheetType = word ? "" : sheets.indices.map { index in
            #"<Override PartName="/xl/worksheets/sheet\#(index + 1).xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>"#
        }.joined()
        let stylesType = word ? "" : #"<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>"#
        let runningTypes = word ? layout.runningParts.map {
            "<Override PartName=\"/word/\($0)1.xml\" ContentType=\"\(mime)wordprocessingml.\($0)+xml\"/>"
        }.joined() : ""
        let types = """
        <Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">
        \(word ? #"<Default Extension="jpg" ContentType="image/jpeg"/><Default Extension="png" ContentType="image/png"/>"# : "")
        <Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/>
        <Override PartName="/\(main)" ContentType="\(mime)\(family).main+xml"/>\(sheetType)\(stylesType)\(runningTypes)</Types>
        """
        func relationships(_ type: String, _ path: String) -> String {
            """
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">
            <Relationship Id="rId1" Type="\(rel)/\(type)" Target="\(path)"/></Relationships>
            """
        }
        var files = [("[Content_Types].xml", types), ("_rels/.rels", relationships("officeDocument", main))]
        var expected: [OfficeParagraph] = []
        var media = [(String,Data)]()
        if word {
            guard text.utf8.count <= 300_000 else { throw OfficeIssue.tooLarge }
            expected = styled ?? OfficeParagraph.plain(text, title: formatTitle)
            guard expected.count <= 5000, expected.reduce(0, { $0 + $1.runs.count }) <= 15000 else { throw OfficeIssue.tooLarge }
            var paragraphs = "", links = ""
            let section = try layout.xml()
            var imageBytes = 0
            for index in expected.indices {
                if let image = expected[index].image {
                    imageBytes += image.bytes.count
                    guard media.count < 12, imageBytes <= 4_000_000 else { throw OfficeIssue.tooLarge }
                    expected[index].image = image.scaled(to:layout)
                    let id = media.count + 1
                    let path = "media/image\(id).\(image.ext)"
                    media.append(("word/" + path,image.bytes))
                    links += "<Relationship Id=\"rId\(id)\" Type=\"\(rel)/image\" Target=\"\(path)\"/>"
                }
                for (number,run) in expected[index].runs.enumerated() where !run.link.isEmpty {
                    guard OfficeRun.validLink(run.link), links.utf8.count < 1_990_000 else { throw OfficeIssue.incompatible }
                    let target = escape(run.link).replacingOccurrences(of:"\"",with:"&quot;")
                    links += "<Relationship Id=\"link\(index)_\(number)\" Type=\"\(rel)/hyperlink\" Target=\"\(target)\" TargetMode=\"External\"/>"
                }
                paragraphs += try expected[index].xml(width:layout.bodyWidth,imageID:media.count,block:index)
                guard paragraphs.utf8.count < 2_000_000 else { throw OfficeIssue.tooLarge }
            }
            for kind in layout.runningParts {
                files.append(("word/\(kind)1.xml", try layout.runningXML(kind)))
                links += "<Relationship Id=\"rId\(kind)\" Type=\"\(rel)/\(kind)\" Target=\"\(kind)1.xml\"/>"
            }
            if !links.isEmpty {
                files.append(("word/_rels/document.xml.rels","<Relationships xmlns=\"http://schemas.openxmlformats.org/package/2006/relationships\">\(links)</Relationships>"))
            }
            files.append((main, """
            <w:document xmlns:w="http://schemas.openxmlformats.org/wordprocessingml/2006/main"
                xmlns:r="\(rel)" xmlns:wp="http://schemas.openxmlformats.org/drawingml/2006/wordprocessingDrawing"
                xmlns:a="http://schemas.openxmlformats.org/drawingml/2006/main" xmlns:pic="http://schemas.openxmlformats.org/drawingml/2006/picture">
                <w:body>\(paragraphs)\(section)</w:body></w:document>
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
            <Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">\(links)<Relationship Id="rIdStyles" Type="\(rel)/styles" Target="styles.xml"/></Relationships>
            """))
            files.append(("xl/styles.xml", WorkbookStyles.xml))
            for (index, sheet) in sheets.enumerated() {
                var xml = "<worksheet xmlns=\"\(ns)\"><sheetData>"
                for row in 0..<OfficeSheet.rows {
                    xml += "<row r=\"\(row+1)\">"
                    for i in row*OfficeSheet.width..<((row+1)*OfficeSheet.width) where !sheet.cells[i].isEmpty || sheet.style(i) != 0 {
                        let raw = sheet.cells[i]
                        xml += "<c r=\"\(OfficeSheet.address(i))\" s=\"\(sheet.style(i))\""
                        if !sheet.literal.contains(i), raw.hasPrefix("=") {
                            let result = try sheet.evaluate(i,workbook:sheets)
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
        let bytes = OfficePackage.pack(files,media:media)
        guard bytes.count <= 5_000_000 else { throw OfficeIssue.tooLarge }
        let check = OfficeReader()
        try check.read(bytes, word: word)
        if word {
            guard check.text == text, check.document == expected, check.layout == layout else { throw OfficeIssue.incompatible }
        } else {
            guard check.sheets.count == sheets.count else { throw OfficeIssue.incompatible }
            for (original, copy) in zip(sheets, check.sheets) {
                guard original.name == copy.name, original.bold == copy.bold, original.formats == copy.formats else { throw OfficeIssue.incompatible }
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
    private(set) var layout = WordLayout()
    private var media = WordMedia()
    private var activeLink = ""
    private var drawing = false, imageWidth = 0, imageHeight = 0, alt = ""
    private var inTable = false, headerRow = false, banded = false, keepRows = false
    private var runningIDs = [String:String]()
    private var span = 1, vertical = ""
    private var tableSpans = [Int:Int](), continuations = Set<Int>(), restarts = Set<Int>()
    private var tableRows = [[String]](), tableRow = [String](), cellParts = [String]()
    private var paragraph = OfficeParagraph()
    private var run = OfficeRun()
    private var hasRun = false
    private var runCount = 0
    private var seen = Set<Int>()
    private var styles = WorkbookStyles()
    private var position: Int?, type = "", current = "", part = "", formula = ""
    private var shared = false, word = false, paragraphs = 0, bytes = 0
    func read(_ data: Data, word: Bool) throws {
        guard data.count <= 5_000_000 else { throw OfficeIssue.tooLarge }
        self.word = word
        document = []; hasRun = false; runCount = 0; part = ""; position = nil
        sheets = []; strings = []; text = ""; bytes = 0; paragraphs = 0; shared = false
        if word {
            layout = WordLayout(); media = WordMedia(); drawing = false; inTable = false
            runningIDs = [:]
            try media.prepare(data)
            guard let xml = try OfficePackage.member("word/document.xml", in: data) else { throw OfficeIssue.incompatible }
            try parse(xml)
            guard !document.isEmpty else { throw OfficeIssue.incompatible }
            for (kind,id) in runningIDs {
                let part = try media.running(id,kind:kind)
                if kind == "header" { layout.header = part.text }
                else { layout.footer = part.text; layout.pageNumbers = part.hasPageNumber }
            }
            text = document.map(\.text).joined(separator: "\n")
            guard text.utf8.count <= 300_000 else { throw OfficeIssue.tooLarge }
            return
        }
        styles = WorkbookStyles()
        if let info = try OfficePackage.member("xl/styles.xml", in:data) { try styles.load(info) }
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
                paragraph = OfficeParagraph(); activeLink = ""
            case "hyperlink": activeLink = media.links[attributes["r:id"] ?? attributes["id"] ?? ""] ?? ""
            case "highlight": if OfficeRun.highlights.contains(value) { run.highlight = value }
            case "vertAlign": if ["superscript","subscript"].contains(value) { run.baseline = value }
            case "headerReference","footerReference":
                if (attributes["w:type"] ?? attributes["type"]) == "default",
                   let id = attributes["r:id"] ?? attributes["id"] {
                    runningIDs[name == "headerReference" ? "header" : "footer"] = id
                }
            case "pgSz":
                if let width = Int(attributes["w:w"] ?? attributes["w"] ?? ""), let height = Int(attributes["w:h"] ?? attributes["h"] ?? "") {
                    layout.landscape = width > height
                    layout.paper = (11890...11920).contains(min(width,height)) ? "A4" : "Letter"
                }
            case "pgMar":
                if let margin = Int(attributes["w:left"] ?? attributes["left"] ?? ""), (360...2880).contains(margin) { layout.margin = margin }
            case "cols": layout.columns = (attributes["w:num"] ?? attributes["num"]) == "2" ? 2 : 1
            case "outlineLvl":
                if let level = Int(value), (0...8).contains(level) { paragraph.heading = level+1 }
            case "ind":
                if let left = Int(attributes["w:left"] ?? attributes["left"] ?? ""), (0...2880).contains(left) { paragraph.indent = left }
                if let right = Int(attributes["w:right"] ?? attributes["right"] ?? ""), (0...2880).contains(right) { paragraph.rightIndent = right }
                if let first = Int(attributes["w:firstLine"] ?? attributes["firstLine"] ?? ""), (0...2880).contains(first) { paragraph.firstLine = first }
                if let hanging = Int(attributes["w:hanging"] ?? attributes["hanging"] ?? ""), (1...2880).contains(hanging) { paragraph.firstLine = -hanging }
            case "keepLines": paragraph.keepLines = enabled
            case "widowControl": paragraph.widowControl = enabled
            case "keepNext": paragraph.keepNext = enabled
            case "pageBreakBefore": paragraph.pageBreakBefore = enabled
            case "tbl":
                guard !inTable else { parser.abortParsing(); return }
                tableSpans = [:]; continuations = []; restarts = []
                inTable = true; tableRows = []; headerRow = false; banded = false; keepRows = false
            case "tblLook":
                if inTable { banded = (attributes["w:noHBand"] ?? attributes["noHBand"]) == "0" }
            case "cantSplit": if inTable && tableRows.isEmpty { keepRows = enabled }
            case "tr": tableRow = []
            case "tblHeader": if inTable && tableRows.isEmpty { headerRow = enabled }
            case "tc": cellParts = []; span = 1; vertical = ""
            case "gridSpan":
                guard let width = Int(value), (1...8).contains(width) else { parser.abortParsing(); return }
                span = width
            case "vMerge": vertical = value.isEmpty ? "continue" : value
            case "hMerge": parser.abortParsing(); return
            case "shd":
                if !inTable, !hasRun, let fill = attributes["w:fill"] ?? attributes["fill"], OfficeParagraph.fills.contains(fill) {
                    paragraph.callout = fill
                }
            case "drawing":
                guard !inTable, !drawing, paragraph.image == nil, run.text.isEmpty else { parser.abortParsing(); return }
                drawing = true; imageWidth = 0; imageHeight = 0; alt = ""
            case "extent":
                if drawing {
                    imageWidth = Int(attributes["cx"] ?? "") ?? 0
                    imageHeight = Int(attributes["cy"] ?? "") ?? 0
                }
            case "docPr": if drawing { alt = attributes["descr"] ?? "" }
            case "blip":
                if drawing {
                    guard paragraph.image == nil, let id = attributes["r:embed"] ?? attributes["embed"],
                          let picture = try? media.image(id,caption:alt,width:imageWidth,height:imageHeight)
                    else { parser.abortParsing(); return }
                    paragraph.image = picture
                }
            case "jc":
                if ["left","right","center","both"].contains(value) { paragraph.alignment = value }
            case "spacing":
                if let before = Int(attributes["w:before"] ?? attributes["before"] ?? ""), (0...31680).contains(before) { paragraph.before = before }
                if (attributes["w:lineRule"] ?? attributes["lineRule"] ?? "auto") == "auto",
                   let line = Int(attributes["w:line"] ?? attributes["line"] ?? ""), (120...1200).contains(line) { paragraph.lineHeight = line }
                if let after = Int(attributes["w:after"] ?? attributes["after"] ?? ""), (0...31680).contains(after) { paragraph.after = after }
            case "r":
                runCount += 1
                guard runCount <= 15000 else { parser.abortParsing(); return }
                run = OfficeRun(link:activeLink); hasRun = true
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
            if let id = Int(attributes["s"] ?? ""), styles.styles.indices.contains(id) {
                let (format, bold) = styles.styles[id]
                if format != .general { page.formats[cell] = format }
                if bold { page.bold.insert(cell) }
            }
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
            switch name {
            case "hyperlink": activeLink = ""
            case "drawing":
                guard paragraph.image != nil else { parser.abortParsing(); return }
                drawing = false; hasRun = false
            case "r":
                if hasRun { paragraph.runs.append(run); hasRun = false }
            case "p":
                if inTable { cellParts.append(paragraph.text) }
                else {
                    if paragraph.runs.isEmpty && paragraph.image == nil { paragraph.runs.append(OfficeRun()) }
                    document.append(paragraph)
                }
            case "tc":
                guard tableRow.count + span <= 8 else { parser.abortParsing(); return }
                let key = tableRows.count*8 + tableRow.count
                if span > 1 { tableSpans[key] = span }
                let cell = cellParts.joined(separator:"\n")
                if vertical == "restart" { restarts.insert(key) }
                else if vertical == "continue" {
                    guard cell.isEmpty, restarts.contains(key-8) || continuations.contains(key-8),
                          (tableSpans[key-8] ?? 1) == span else { parser.abortParsing(); return }
                    continuations.insert(key)
                } else if !vertical.isEmpty { parser.abortParsing(); return }
                tableRow.append(cell)
                tableRow += Array(repeating:"",count:span-1)
            case "tr":
                guard tableRows.count < 50, !tableRow.isEmpty,
                      tableRows.isEmpty || tableRows.first?.count == tableRow.count else { parser.abortParsing(); return }
                tableRows.append(tableRow)
            case "tbl":
                guard inTable, !tableRows.isEmpty else { parser.abortParsing(); return }
                inTable = false
                document.append(OfficeParagraph(table:tableRows,headerRow:headerRow,banded:banded,keepRows:keepRows,spans:tableSpans,down:continuations))
            default: break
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

private final class WorkbookStyles: NSObject, XMLParserDelegate {
    static var xml: String {
        let items = (0...1).flatMap { font in
            OfficeSheet.Format.allCases.map { format in
                #"<xf numFmtId="\#(format.numberID)" fontId="\#(font)" fillId="0" borderId="0" xfId="0" applyNumberFormat="1" applyFont="1"/>"#
            }
        }
        return """
        <styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">
        <numFmts count="1"><numFmt numFmtId="164" formatCode="&quot;$&quot;#,##0.00"/></numFmts>
        <fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>
        <fills count="2"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill></fills>
        <borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>
        <cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>
        <cellXfs count="\(items.count)">\(items.joined())</cellXfs>
        <cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles>
        </styleSheet>
        """
    }
    var styles = [(OfficeSheet.Format,Bool)]()
    private var fonts = [Bool]()
    private var inFont = false, inStyles = false, dollar = false
    func load(_ data: Data) throws {
        guard let text = String(data:data,encoding:.utf8), !text.contains("<!"), !text.contains("\u{0}") else { throw OfficeIssue.incompatible }
        let parser = XMLParser(data:data)
        parser.delegate = self
        parser.shouldProcessNamespaces = true
        parser.shouldResolveExternalEntities = false
        guard parser.parse(), parser.parserError == nil else { throw OfficeIssue.incompatible }
    }
    func parser(_ parser: XMLParser, didStartElement name:String, namespaceURI:String?, qualifiedName:String?, attributes:[String:String]) {
        switch name {
        case "font": inFont = true; fonts.append(false)
        case "b" where inFont: fonts[fonts.count-1] = !["0","false"].contains(attributes["val"] ?? "1")
        case "numFmt" where attributes["numFmtId"] == "164": dollar = attributes["formatCode"] == "\"$\"#,##0.00"
        case "cellXfs": inStyles = true
        case "xf" where inStyles:
            let id = Int(attributes["numFmtId"] ?? "") ?? 0
            let font = Int(attributes["fontId"] ?? "") ?? 0
            let format = OfficeSheet.Format.allCases.first { $0.numberID == id && (id != 164 || dollar) } ?? .general
            styles.append((format,fonts.indices.contains(font) && fonts[font]))
        default: break
        }
    }
    func parser(_ parser: XMLParser, didEndElement name:String, namespaceURI:String?, qualifiedName:String?) {
        if name == "font" { inFont = false }
        if name == "cellXfs" { inStyles = false }
    }
}

/// Formatting preferences only. Values and document text stay in the open editor.
struct WordRecipe: Codable, Equatable {
    var headings = true
    var emphasize = true
    var banding = true
    var dateFields = true
    var contents = false
    var numbers = true
    var keepTogether = true

    func apply(_ original:[OfficeParagraph],layout:WordLayout,date:String) throws -> ([OfficeParagraph],WordLayout) {
        var blocks = original, paper = layout
        if dateFields {
            blocks = try OfficeParagraph.merge(blocks,field:"today",value:date).0
            paper.header = paper.header.replacingOccurrences(of:"{{today}}",with:date)
            paper.footer = paper.footer.replacingOccurrences(of:"{{today}}",with:date)
        }
        if numbers { paper.pageNumbers = true }
        var outline = [OfficeParagraph]()
        for index in blocks.indices {
            var block = blocks[index]
            if block.table != nil {
                if banding {
                    block.banded = true
                    if !block.down.contains(where:{ $0 < 16 }) { block.headerRow = true }
                }
                if keepTogether { block.keepRows = true }
            } else {
                if headings, let first = block.runs.first {
                    let level = first.text.prefix(while: { $0 == "#" }).count
                    if (1...6).contains(level), first.text.dropFirst(level).hasPrefix(" "), first.text.count > level+1 {
                        block.runs[0].text.removeFirst(level+1)
                        block.heading = level
                    }
                }
                if block.heading > 0 {
                    if keepTogether { block.keepNext = true }
                    if emphasize {
                        block.after = 160
                        for i in block.runs.indices {
                            block.runs[i].halfPoints = max(24,40-4*block.heading)
                            block.runs[i].bold = true
                            block.runs[i].color = "183650"
                        }
                    }
                    if contents && !block.text.isEmpty {
                        outline.append(OfficeParagraph(runs:[OfficeRun(text:block.text)],indent:min(2880,240*(block.heading-1))))
                    }
                }
            }
            blocks[index] = block
        }
        if !outline.isEmpty {
            guard blocks.count + outline.count + 1 <= 5000 else { throw OfficeIssue.tooLarge }
            outline.insert(OfficeParagraph(runs:[OfficeRun(text:"Contents",bold:true,halfPoints:32)],keepNext:true),at:0)
            blocks.insert(contentsOf:outline,at:0)
        }
        guard blocks.map(\.text).joined(separator:"\n").utf8.count <= 300_000 else { throw OfficeIssue.tooLarge }
        return (blocks,paper)
    }
}
