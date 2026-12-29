import Foundation

@main
enum OfficeTest {
    static func reject(_ block: () throws -> Void) {
        do { try block(); preconditionFailure("Invalid input accepted") }
        catch { }
    }

    static func main() throws {
        let styled = [OfficeParagraph(alignment:"center",after:180,runs:[
            OfficeRun(text:"One\t",bold:true,italic:true,halfPoints:36,color:"007766",font:"Arial"),
            OfficeRun(text:"& two\nthree",underline:true,strike:true)])]
        let rich = try OfficeXML.export(text:styled[0].text,sheets:[],word:true,styled:styled)
        var testSheet35 = OfficeSheet()
        testSheet35.cells[0] = "=1+1"; testSheet35.bold.insert(0)
        var officeDraft35 = OfficeCheckpoint(word:true,rich:styled,layout:WordLayout(),formatTitle:false,text:styled[0].text,
            sheets:[testSheet35],page:0,selected:0,openedWord:rich,openedSheet:nil,openedBlocks:styled,openedLayout:WordLayout(),openedPages:[])
        let savedOffice35 = try JSONDecoder().decode(OfficeCheckpoint.self,from:JSONEncoder().encode(officeDraft35))
        precondition(savedOffice35.valid && savedOffice35 == officeDraft35)
        officeDraft35.selected = OfficeSheet.capacity
        precondition(!officeDraft35.valid)
        let decoded = OfficeReader()
        try decoded.read(rich,word:true)
        precondition(decoded.document == styled)
        let flow = OfficeParagraph(runs:[OfficeRun(text:"Hanging indent")],indent:720,keepLines:true,widowControl:false,before:240,rightIndent:180,firstLine:-360)
        let flowDoc = try OfficeXML.export(text:flow.text,sheets:[],word:true,styled:[flow])
        try decoded.read(flowDoc,word:true)
        precondition(decoded.document == [flow])
        let workflow = WordRecipe(contents:true)
        let (outlined,paper) = try workflow.apply(OfficeParagraph.plain("# Brief\n## Delivery\n{{today}}",title:false),
                                                    layout:WordLayout(header:"{{today}}"),date:"May 2")
        precondition(outlined.count == 6 && outlined[3].heading == 1 && outlined[4].heading == 2)
        precondition(outlined[3].runs.first?.bold == true && outlined.last?.text == "May 2")
        precondition(paper.header == "May 2" && paper.pageNumbers)
        let automated = try OfficeXML.export(text:outlined.map(\.text).joined(separator:"\n"),sheets:[],word:true,styled:outlined,layout:paper)
        try decoded.read(automated,word:true)
        precondition(decoded.document == outlined && decoded.layout == paper)
        let linkedText = OfficeRun(text:"Web source",underline:true,highlight:"yellow",baseline:"superscript",link:"https://example.org/info?a=1&b=2")
        let richLink = try OfficeXML.export(text:linkedText.text,sheets:[],word:true,styled:[OfficeParagraph(runs:[linkedText])])
        try decoded.read(richLink,word:true)
        precondition(decoded.document.first?.runs.first == linkedText)
        reject { _ = try OfficeXML.export(text:"bad",sheets:[],word:true,styled:[OfficeParagraph(runs:[OfficeRun(text:"bad",link:"file:///private")])]) }
        let photoBytes = Data(base64Encoded:"iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAIAAACQd1PeAAAADElEQVR4nGNgSPkPAAHLAWRRDtICAAAAAElFTkSuQmCC")!
        let photo = try WordImage(bytes:photoBytes,caption:"Example & test",width:127000,height:127000)
        let layout = WordLayout(paper:"A4",landscape:true,margin:720,columns:2,header:"A & B",footer:"Draft <1>",pageNumbers:true)
        let blocks = [OfficeParagraph(runs:[OfficeRun(text:"{{name}}")],heading:1,lineHeight:360,indent:180,pageBreakBefore:true,keepNext:true),
                      OfficeParagraph(table:[["Name","Hours"],["{{name}}","2\n3"]],headerRow:true,banded:true,keepRows:true),
                      OfficeParagraph(alignment:"center",image:photo)]
        let (filled,replaced) = try OfficeParagraph.merge(blocks,field:"name",value:"A & B")
        precondition(replaced == 2 && filled[1].table?[1][0] == "A & B")
        let designed = try OfficeXML.export(text:filled.map(\.text).joined(separator:"\n"),sheets:[],word:true,styled:filled,layout:layout)
        try decoded.read(designed,word:true)
        precondition(decoded.document == filled && decoded.layout == layout)
        let mediaBytes = try OfficePackage.member("word/media/image1.png",in:designed)
        precondition(mediaBytes == photoBytes)
        let template = [OfficeParagraph(runs:[OfficeRun(text:"Hello {{name}}")]),
                        OfficeParagraph(table:[["{{name}}","{{hours}}"]])]
        let letters = try OfficeParagraph.letters(template,csv:Data("name,hours\n\"Smith, Jo\",2\nLee,4".utf8))
        precondition(letters.count == 2 && letters.blocks.count == 4)
        precondition(letters.blocks[0].text == "Hello Smith, Jo")
        precondition(letters.blocks[2].pageBreakBefore && letters.blocks[3].table == [["Lee","4"]])
        let batch = try OfficeXML.export(text:letters.blocks.map(\.text).joined(separator:"\n"),sheets:[],word:true,
                                         styled:letters.blocks,layout:WordLayout(pageNumbers:true))
        try decoded.read(batch,word:true)
        precondition(decoded.document == letters.blocks && decoded.layout == WordLayout(pageNumbers:true))
        reject { _ = try OfficeParagraph.letters(template,csv:Data("name,name\nA,B".utf8)) }
        reject { _ = try OfficeParagraph.letters(template,csv:Data("unknown\nA".utf8)) }
        reject { _ = try OfficeParagraph.letters(template,csv:Data("name\nA".utf8)) }
        reject { _ = try OfficeParagraph.letters(template,csv:Data("name,hours\n{{hours}},1".utf8)) }
        reject { _ = try OfficeXML.export(text:"x",sheets:[],word:true,styled:[OfficeParagraph(table:[["x"],["y","z"]])]) }
        var combined = OfficeParagraph(table:[["Heading","","Value"],["A","B","10"],["","C","20"]],headerRow:true)
        combined.mergeCell(0,vertically:false)
        combined.mergeCell(8,vertically:true)
        precondition(combined.spans[0] == 2 && combined.down.contains(16))
        precondition(!combined.canMerge(8,vertically:false) && !combined.canMerge(1,vertically:true))
        let decorated = [OfficeParagraph(runs:[OfficeRun(text:"Reminder")],callout:"FFF2CC"),combined]
        let mergedDoc = try OfficeXML.export(text:decorated.map(\.text).joined(separator:"\n"),sheets:[],word:true,styled:decorated)
        try decoded.read(mergedDoc,word:true)
        precondition(decoded.document == decorated)
        combined.table?[0][1] = "Hidden data"
        reject { _ = try combined.xml(width:8000,imageID:0) }
        var sales = OfficeSheet(name:"Sam's sales"), totals = OfficeSheet(name:"Totals")
        sales.cells[25974] = "2"
        sales.cells[25975] = "4"
        totals.cells[0] = "=SUM('Sam''s sales'!A1000:B1000)"
        totals.cells[1] = "=ROUNDUP('Sam''s sales'!A1000/3,1)"
        totals.cells[2] = "=VARP('Sam''s sales'!A1000:B1000)+SUMSQ(2,3)"
        sales.cells[0] = "=Totals!A1*2"
        let linked = try OfficeXML.export(text:"",sheets:[sales,totals],word:false)
        try decoded.read(linked,word:false)
        let linkedResults = try (0...2).map { try decoded.sheets[1].evaluate($0,workbook:decoded.sheets) }
        precondition(linkedResults == [6,0.7,14])
        totals.cells[0] = "='Sam''s sales'!A1"
        reject { _ = try sales.evaluate(0,workbook:[sales,totals]) }
        var lookup = OfficeSheet()
        lookup.cells[0] = "1"; lookup.cells[1] = "8"
        lookup.cells[26] = "2"; lookup.cells[27] = "12"
        lookup.cells[4] = "=SUMIFS(B1:B2,A1:A2,\">1\",B1:B2,\"<20\")"
        lookup.cells[5] = "=AVERAGEIFS(B1:B2,A1:A2,\">0\")"
        lookup.cells[6] = "=COUNTIFS(A1:A2,\">0\",B1:B2,\"<=10\")"
        let filtered = try [4,5,6].map { try lookup.evaluate($0) }
        precondition(filtered == [12,10,1])
        lookup.cells[2] = "=VLOOKUP(2,A1:B2,2,0)"
        lookup.cells[3] = "=INDEX(A1:B2,MATCH(1,A1:A2,0),2)"
        lookup.cells[OfficeSheet.capacity-1] = "=SUMPRODUCT(A1:A2,B1:B2)"
        precondition(OfficeSheet.address(OfficeSheet.capacity-1) == "Z2000")
        let expanded = try OfficeXML.export(text:"",sheets:[lookup],word:false)
        try decoded.read(expanded,word:false)
        let answers = try [2,3,OfficeSheet.capacity-1].map { try decoded.sheet.evaluate($0) }
        precondition(answers == [12,8,32])
        for invalid in ["=INDEX(A1:B2,0,2)","=MATCH(1,A1:A2,1)","=SUMPRODUCT(A1:A2,B1:B3)"] {
            lookup.cells[2] = invalid
            reject { _ = try lookup.evaluate(2) }
        }
        var series = OfficeSheet()
        series.cells[0] = "10"
        series.cells[26] = "20"
        series.cells[1] = "=IF(A1>10,A1+$A$1,0)"
        series.bold.insert(1)
        series.formats[1] = .dollars
        try series.fill(from:1,through:27,onlyStyle:false)
        precondition(series.cells[27] == "=IF(A2>10,A2+$A$1,0)" && series.bold.contains(27) && series.formats[27] == .dollars)
        series.cells[2] = "=SUMIF(A1:A2,\">=20\",B1:B2)"
        series.cells[3] = "=AVERAGEIF(A1:A2,\"<>10\")"
        series.cells[4] = "=COUNTIF(A1:A2,\"<20\")"
        let sampleBook = try OfficeXML.export(text:"",sheets:[series],word:false)
        let sampleReader = OfficeReader()
        try sampleReader.read(sampleBook,word:false)
        let check = try [1,27,2,3,4].map { try sampleReader.sheet.evaluate($0) }
        precondition(check == [0,30,30,20,1])
        reject { try series.fill(from:1,through:53,onlyStyle:false) }
        precondition(series.cells[53].isEmpty)
        var maths = OfficeSheet()
        maths.cells[0] = "10"
        maths.cells[26] = "=A1*2+3"
        maths.cells[52] = "=ROUND(SUM(A1:A2)*1.08,2)"
        maths.cells[53] = "=MEDIAN(A1:A3)"
        maths.cells[54] = "=POWER(2,3)+MOD(9,4)+INT(-1.5)"
        maths.cells[55] = "=SQRT(81)+PRODUCT(2,3)+ABS(-4)"
        maths.formats[52] = .dollars
        maths.formats[53] = .percent
        maths.bold = [0,52,104]
        let workbookBytes = try OfficeXML.export(text:"",sheets:[maths],word:false)
        let workbookReader = OfficeReader()
        try workbookReader.read(workbookBytes,word:false)
        let roundtrip = workbookReader.sheet
        let results = try [52,53,54,55].map { try roundtrip.evaluate($0) }
        precondition(results == [35.64,23,7,19])
        precondition(roundtrip.formats == maths.formats && roundtrip.bold == maths.bold)
        for invalid in ["=SUM(A1:A5)","=1/0","=1+","=INDIRECT(A1)","=A1!B3","=SUM(A1:B2)junk"] {
            maths.cells[0] = invalid
            reject { _ = try maths.evaluate(0) }
        }
        var first = OfficeSheet(name: "A & B")
        first.cells[0] = "5"
        first.cells[1] = "=A1*3"
        var stats = OfficeSheet()
        stats.cells[0] = "2"
        stats.cells[26] = "8"
        for (name, expected) in [("COUNT",2.0),("AVERAGE",5.0),("MIN",2.0),("MAX",8.0)] {
            stats.cells[1] = "=\(name)(A1:A3)"
            let answer = try stats.evaluate(1)
            precondition(answer == expected)
        }
        stats.cells[1] = "=AVERAGE(C1:C2)"
        reject { _ = try stats.evaluate(1) }
        let titleBytes = try OfficeXML.export(text: "Title\nBody", sheets: [], word: true, formatTitle: true)
        let document = try OfficePackage.member("word/document.xml", in: titleBytes)
        precondition(String(decoding: document ?? Data(), as: UTF8.self).contains("<w:b/>"))
        var second = OfficeSheet(name: "Notes")
        second.cells[0] = "007"
        second.cells[1] = "=A1+2"
        second.literal = [0, 1]
        let bytes = try OfficeXML.export(text: "", sheets: [first, second], word: false)
        let reader = OfficeReader()
        try reader.read(bytes, word: false)
        precondition(reader.sheets.map(\.name) == [first.name, second.name])
        let calculated = try reader.sheet.evaluate(1)
        precondition(calculated == 15)
        precondition(reader.sheets[1].cells[0] == "007" && reader.sheets[1].display(1) == "=A1+2")
        let csv = try OfficeSheet.csv(Data("=A1*2,005".utf8))
        let escaped = String(decoding: try csv.csv(), as: UTF8.self)
        precondition(escaped.contains("'=A1*2") && escaped.contains("005"))
        reject { _ = try OfficeXML.export(text: "", sheets: [first, first], word: false) }
        reject { _ = try OfficeXML.export(text: "", sheets: (1...9).map { OfficeSheet(name: String($0)) }, word: false) }
        var large = second
        large.cells[5] = String(repeating: "x", count: 300_000)
        reject { _ = try OfficeXML.export(text: "", sheets: [first, large], word: false) }

        let book = #"<workbook xmlns:r="urn:rel"><sheets><sheet name="Only" r:id="rId7"/></sheets></workbook>"#
        func workbook(_ target: String, xml: String = "<worksheet/>") -> Data {
            let link = #"<Relationships><Relationship Type="urn:rel/worksheet" Id="rId7" Target="\#(target)"/></Relationships>"#
            return OfficePackage.pack([("xl/workbook.xml", book), ("xl/_rels/workbook.xml.rels", link), ("xl/worksheets/sheet7.xml", xml)])
        }
        try reader.read(workbook("/xl/worksheets/sheet7.xml"), word: false)
        precondition(reader.sheet.name == "Only")
        reject { try reader.read(workbook("../worksheets/sheet7.xml"), word: false) }
        reject { try reader.read(workbook("https://example.org/sheet7.xml"), word: false) }
        reject { try reader.read(workbook("worksheets/sheet7.xml", xml: #"<worksheet><c r="A1"/><c r="A1"/></worksheet>"#), word: false) }
        reject { try reader.read(workbook("worksheets/sheet7.xml", xml: #"<worksheet><c r="A2001"/></worksheet>"#), word: false) }
        let doc = try OfficeXML.export(text: "Text & data\nMore", sheet: first, word: true)
        try reader.read(doc, word: true)
        precondition(reader.text == "Text & data\nMore")
        print("Office round trips, limits, literal-text protection and relationship checks passed")
    }
}
