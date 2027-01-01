import SwiftUI
import UIKit
import PhotosUI
import PDFKit
import UniformTypeIdentifiers
import ImageIO

struct WordTools: View {
    @Binding var paragraphs:[OfficeParagraph]
    @Binding var layout:WordLayout
    @State private var field = "name"
    @State private var replacement = ""
    @State private var message = ""
    @State private var pending: PhotosPickerItem?
    @State private var merging = false
    @State private var matches = 0
    var body: some View {
        Section {
            DisclosureGroup("Page layout") {
                Picker("Paper",selection:$layout.paper) {
                    Text("Letter").tag("Letter"); Text("A4").tag("A4")
                }
                Toggle("Landscape",isOn:$layout.landscape)
                Stepper("Columns • \(layout.columns)",value:$layout.columns,in:1...2)
                Stepper("Margins • \(Double(layout.margin)/1440,specifier:"%.2f") in",value:$layout.margin,in:360...2880,step:180)
                TextField("Header on each page",text:$layout.header)
                TextField("Footer on each page",text:$layout.footer)
                Toggle("Page numbers in footer",isOn:$layout.pageNumbers)
                Text("These settings apply to the entire exported copy. Photos shrink to fit a column.").font(.caption)
            }
            DisclosureGroup("Fill template fields") {
                Text("Type a field such as {{name}} in a single text segment or table cell. Fill all matching fields at once.").font(.caption)
                TextField("Field name",text:$field).guideField("Field name",empty:field.isEmpty).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Replacement",text:$replacement,axis:.vertical)
                Button("Use today’s date") { replacement = Date.now.formatted(date:.long,time:.omitted) }
                Button("Review replacements") { merge(apply:false) }
            }
            NavigationLink("Save or reuse a template") { WordTemplateShelf(blocks:$paragraphs,layout:$layout) }
            NavigationLink("Automate formatting and fields") {
                WordAutomation(blocks:$paragraphs,layout:$layout)
            }
            NavigationLink("Chart from table") {
                WordChartObject(tables:paragraphs.filter { $0.table != nil },append:append)
            }.disabled(!paragraphs.contains(where:{ $0.table != nil }) || paragraphs.compactMap(\.image).count >= 12)
            NavigationLink("Mail merge from CSV") {
                WordMailMerge(template:paragraphs,layout:layout)
            }
            NavigationLink("Insert PDF page as picture") {
                WordPageObject { picture in append(OfficeParagraph(alignment:"center",image:picture)) }
            }.disabled(paragraphs.compactMap(\.image).count >= 12)
            Button("Insert callout") { append(OfficeParagraph(runs:[OfficeRun(text:"Note",bold:true),OfficeRun(text:" Add details here.")],callout:"E6EFF8")) }
            Button("Insert table") { append(OfficeParagraph(table:[["Item","Value"],["",""]],headerRow:true)) }
            PhotosPicker("Insert photo",selection:$pending,matching:.images)
                .disabled(paragraphs.compactMap(\.image).count >= 12)
            EditButton()
            if !message.isEmpty { Text(message).font(.caption) }
        }
        .task(id:pending) { await loadPicture() }
        .confirmationDialog("Replace \(matches) occurrences of {{\(field)}}?",isPresented:$merging,titleVisibility:.visible) {
            Button("Fill fields") { merge(apply:true) }
        }
    }
    private func merge(apply:Bool) {
        do {
            let (result,count) = try OfficeParagraph.merge(paragraphs,field:field,value:replacement)
            guard count > 0 else { message = "No matching fields."; return }
            if !apply { matches = count; merging = true; return }
            guard matches == count else { message = "Document changed. Review again."; return }
            paragraphs = result
            message = "Filled \(count) fields."
        } catch { message = "Use a short field name with letters, numbers or underscores. Keep the result below 300 KB." }
    }
    private func append(_ item: OfficeParagraph) {
        guard paragraphs.count < 5000 else { message = "Document block limit reached."; return }
        paragraphs.append(item)
        message = "Added block \(paragraphs.count). Tap to edit or choose Edit to move it."
    }
    static func thumbnail(_ bytes:Data,edge:Int) -> CGImage? {
        guard let source = CGImageSourceCreateWithData(bytes as CFData,nil) else { return nil }
        let options:[CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,
            kCGImageSourceCreateThumbnailWithTransform:true,kCGImageSourceThumbnailMaxPixelSize:edge]
        return CGImageSourceCreateThumbnailAtIndex(source,0,options as CFDictionary)
    }
    private func loadPicture() async {
        guard let pending else { return }
        do {
            guard let bytes = try await pending.loadTransferable(type:Data.self), bytes.count <= 30_000_000,
                  let preview = Self.thumbnail(bytes,edge:1440) else { throw OfficeIssue.tooLarge }
            try Task.checkCancellation()
            guard let reduced = UIImage(cgImage:preview).jpegData(compressionQuality:0.76),
                  paragraphs.compactMap(\.image).reduce(reduced.count,{$0+$1.bytes.count}) <= 4_000_000
            else { throw OfficeIssue.tooLarge }
            let width = min(5 * 914400, preview.width * 9525)
            let picture = try WordImage(bytes:reduced,caption:"",width:width,height:width * preview.height / preview.width)
            append(OfficeParagraph(alignment:"center",image:picture))
        } catch {
            if !Task.isCancelled { message = "Could not add photo. Choose a smaller photo and keep total embedded images below 4 MB." }
        }
        if !Task.isCancelled { self.pending = nil }
    }
}

struct WordTableEditor: View {
    @Binding var draft: OfficeParagraph
    private var rows: [[String]] { draft.table ?? [] }
    private var count:Int { rows.first?.count ?? 0 }
    private func sort(_ column:Int,ascending:Bool) {
        let skip = draft.headerRow ? 1 : 0
        let sorted = rows.dropFirst(skip).sorted {
            let order = $0[column].localizedStandardCompare($1[column])
            return ascending ? order == .orderedAscending : order == .orderedDescending
        }
        draft.table = Array(rows.prefix(skip)) + sorted
    }
    var body: some View {
        Section("Table layout") {
            Toggle("Repeat header row",isOn:$draft.headerRow)
            Toggle("Shade alternate rows",isOn:$draft.banded)
            Toggle("Keep each row together",isOn:$draft.keepRows)
            if draft.merged {
                Button("Unmerge all cells") { draft.spans = [:]; draft.down = [] }
            }
            Text("Merge into empty cells to the right or below. Unmerge before sorting or removing rows and columns.").font(.caption)
            Menu("Sort rows by column") {
                ForEach(0..<count,id:\.self) { column in
                    Menu("Column \(column + 1)") {
                        Button("Ascending") { sort(column,ascending:true) }
                        Button("Descending") { sort(column,ascending:false) }
                    }
                }
            }
            .disabled(draft.merged || rows.count <= (draft.headerRow ? 2 : 1))
            Button("Add row") { let cells = Array(repeating:"",count:count); draft.table?.append(cells) }.disabled(rows.count >= 50)
            Button("Add column") { draft.table = rows.map { $0 + [""] } }.disabled(count >= 8)
            Button("Remove last column",role:.destructive) { draft.table = rows.map { Array($0.dropLast()) } }.disabled(draft.merged || count <= 1)
        }
        ForEach(rows.indices,id:\.self) { i in
            Section("Row \(i+1)") {
                ForEach(0..<count,id:\.self) { j in
                    let key = 8*i+j
                    if !draft.covered(key) {
                    HStack {
                    TextField("Column \(j+1)",text:Binding(get:{
                        guard rows.indices.contains(i), rows[i].indices.contains(j) else { return "" }
                        return rows[i][j]
                    },set:{ text in
                        guard rows.indices.contains(i), rows[i].indices.contains(j) else { return }
                        draft.table?[i][j] = text
                    }),axis:.vertical)
                    WordCellMerge(draft:$draft,key:key)
                    }
                    }
                }
                Button("Duplicate row") {
                    let copy = rows[i]
                    draft.table?.insert(copy,at:i+1)
                }.disabled(draft.merged || rows.count >= 50)
                Button("Move row up") { draft.table?.swapAt(i,i-1) }.disabled(draft.merged || i == 0)
                Button("Remove this row",role:.destructive) { draft.table?.remove(at:i) }.disabled(draft.merged || rows.count <= 1)
            }
        }
    }
}

private struct WordCellMerge: View {
    @Binding var draft: OfficeParagraph
    let key: Int
    var body: some View {
        Menu {
            Button("Merge right") { draft.mergeCell(key,vertically:false) }
                .disabled(!draft.canMerge(key,vertically:false))
            Button("Merge down") { draft.mergeCell(key,vertically:true) }
                .disabled(!draft.canMerge(key,vertically:true))
        } label: { Image(systemName:"rectangle.split.2x1") }
        .accessibilityLabel("Merge cell in column \(key%8+1)")
    }
}

struct WordParagraphSettings: View {
    @Binding var draft: OfficeParagraph
    var body: some View {
        if let image = draft.image {
            Section("Picture") {
                if let preview = WordTools.thumbnail(image.bytes,edge:700) {
                    Image(uiImage:UIImage(cgImage:preview)).resizable().scaledToFit().accessibilityLabel(image.caption)
                }
                TextField("Alternative text",text:Binding(get:{draft.image?.caption ?? ""},set:{draft.image?.caption = String($0.prefix(100))}))
                Stepper("Width • \(Double(image.width)/914400,specifier:"%.2f") in",value:Binding(get:{image.width},set:{newWidth in
                    draft.image?.height = max(1,min(32_000_000,newWidth * image.height / image.width))
                    draft.image?.width = newWidth
                }),in:228600...7315200,step:228600)
            }
        }
        Picker("Callout background",selection:$draft.callout) {
            Text("None").tag("")
            Text("Blue").tag("E6EFF8")
            Text("Gold").tag("FFF2CC")
            Text("Green").tag("DCFCE7")
            Text("Rose").tag("FFE5E5")
        }
        Stepper("Heading level • \(draft.heading == 0 ? "Body" : String(draft.heading))",value:$draft.heading,in:0...9)
        DisclosureGroup("Page flow and indents") {
            Toggle("Keep paragraph on one page",isOn:$draft.keepLines)
            Toggle("Avoid single lines across pages",isOn:Binding(get:{draft.widowControl ?? true},set:{ draft.widowControl = $0 }))
            Stepper("Space before • \((draft.before ?? 0)/20) pt",value:Binding(get:{(draft.before ?? 0)/20},set:{ draft.before = 20*$0 }),in:0...1584)
            Stepper("Right indent • \((draft.rightIndent ?? 0)/20) pt",value:Binding(get:{ (draft.rightIndent ?? 0)/20 },set:{ draft.rightIndent = 20*$0 }),in:0...144,step:6)
            Stepper("First line • \((draft.firstLine ?? 0)/20) pt",value:Binding(get:{ (draft.firstLine ?? 0)/20 },set:{ draft.firstLine = 20*$0 }),in:-144...144,step:6)
            Text("Negative first-line values create a hanging indent. Increase the left indent for space.").font(.caption)
        }
        Toggle("Keep with next paragraph",isOn:$draft.keepNext)
        Toggle("Start on new page",isOn:$draft.pageBreakBefore)
        Stepper("Indent • \(Double(draft.indent ?? 0)/1440,specifier:"%.2f") in",value:Binding(get:{draft.indent ?? 0},set:{draft.indent = $0}),in:0...2880,step:180)
        Stepper("Line spacing • \(Double(draft.lineHeight ?? 240)/240,specifier:"%.2f")",value:Binding(get:{draft.lineHeight ?? 240},set:{draft.lineHeight = $0}),in:120...1200,step:60)
    }
}

private struct WordMailMerge: View {
    let template: [OfficeParagraph]
    let layout: WordLayout
    @State private var csv = ""
    @State private var choosing = false
    @State private var working = false
    @State private var exporting = false
    @State private var output: OfficeFile?
    @State private var status = ""
    @State private var preview = ""
    @FocusState private var typing: Bool

    var body: some View {
        CompassForm {
            if !csv.isEmpty {
                let lines = csv.split(whereSeparator:\.isNewline)
                VStack(alignment:.leading) {
                    Text("CSV input · \(lines.count) nonempty lines").font(.headline)
                    if let first = lines.first { Text(verbatim:String(first.prefix(240))).font(.system(.caption,design:.monospaced)) }
                    Text("Check the parsed preview before export.").font(.caption)
                }.padding().compassCard()
            }
            Section("One letter per row") {
                Text("Add fields such as {{name}} to the body of the template. Paste comma-separated rows with matching column names or open a CSV from Files. Up to 99 recipients and 26 columns.")
                Button("Open CSV") { typing = false; choosing = true }
                TextField("name,city\nAlex,Boston",text:$csv,axis:.vertical)
                    .lineLimit(3...8)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($typing)
                    .onChange(of:csv) { _,_ in output = nil; preview = ""; status = "" }
                Button("Prepare combined DOCX") { prepare() }.disabled(csv.isEmpty)
            }
            if working { ProgressView("Preparing…") }
            if !status.isEmpty { Text(status) }
            if output != nil {
                Section("First letter preview") {
                    Text(verbatim:preview)
                    Text("The template stays unchanged. Each additional letter starts on a new page in the exported copy.").font(.caption)
                    Button("Save merged letters") { exporting = true }
                }
            }
        }
        .disabled(working)
        .pageIdentity("WordMailMerge").navigationTitle("Mail merge")
        .toolbar {
            ToolbarItemGroup(placement:.keyboard) {
                Spacer()
                Button("Done") { typing = false }
            }
        }
        .fileImporter(isPresented:$choosing,allowedContentTypes:[.commaSeparatedText,.plainText]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let handle = try FileHandle(forReadingFrom:url)
                defer { try? handle.close() }
                guard let data = try handle.read(upToCount:300_001), data.count <= 300_000,
                      let string = String(data:data,encoding:.utf8) else { throw OfficeIssue.incompatible }
                csv = string
            } catch { status = "Choose a UTF-8 CSV up to 300 KB." }
        }
        .fileExporter(isPresented:$exporting,document:output,contentType:OfficeFile.docx,defaultFilename:"Merged letters") { result in
            do { _ = try result.get(); status = "Merged document saved." }
            catch { status = error.localizedDescription }
        }
    }

    private func prepare() {
        typing = false
        working = true
        output = nil
        status = ""
        let input = Data(csv.utf8), blocks = template, paper = layout
        Task {
            defer { working = false }
            do {
                let (data,count,sample) = try await Task.detached {
                    let letters = try OfficeParagraph.letters(blocks,csv:input)
                    let text = letters.blocks.map(\.text).joined(separator:"\n")
                    let bytes = try OfficeXML.export(text:text,sheets:[],word:true,styled:letters.blocks,layout:paper)
                    let first = letters.blocks.prefix(blocks.count).map(\.text).joined(separator:"\n")
                    return (bytes,letters.count,String(first.prefix(1200)))
                }.value
                output = OfficeFile(data)
                preview = sample
                status = "Prepared \(count) letters."
            } catch {
                status = "Check for unique column names matching your fields and at least one recipient. Try fewer rows if the document includes images or large tables."
            }
        }
    }
}

private struct WordPageObject: View {
    let insert: (WordImage) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var pdf: PDFDocument?
    @State private var number = 1
    @State private var choosing = false
    @State private var caption = ""
    @State private var error = ""
    var body: some View {
        CompassForm {
            if let pdf,pdf.pageCount > 0 {
                HStack {
                    Button("First") { number = 1 }.disabled(number == 1)
                    ProgressView(value:Double(number),total:Double(pdf.pageCount))
                        .accessibilityLabel("Page \(number) of \(pdf.pageCount)")
                    Button("Last") { number = pdf.pageCount }.disabled(number == pdf.pageCount)
                }.buttonStyle(.bordered)
            }
            Button("Open PDF") { choosing = true }
            Text("Insert a picture of one page. Text, links and other pages stay in the original PDF.").font(.caption)
            if let pdf, let page = pdf.page(at:number-1) {
                Stepper("Page \(number) of \(pdf.pageCount)",value:$number,in:1...pdf.pageCount)
                Image(uiImage:page.thumbnail(of:CGSize(width:260,height:340),for:.cropBox))
                    .resizable().scaledToFit().accessibilityLabel("PDF page preview")
                TextField("Alternative text",text:$caption).guideField("Alternative text",empty:caption.isEmpty)
                Button("Insert page") {
                    let image = page.thumbnail(of:CGSize(width:600,height:800),for:.cropBox)
                    do {
                        guard let bytes = image.jpegData(compressionQuality:0.75), image.size.width > 0 else { throw OfficeIssue.incompatible }
                        let width = 4572000
                        let ratio = image.size.height / image.size.width
                        guard ratio.isFinite, ratio > 0, ratio < 7 else { throw OfficeIssue.incompatible }
                        let picture = try WordImage(bytes:bytes,caption:String(caption.prefix(100)),width:width,height:Int(CGFloat(width)*ratio))
                        insert(picture)
                        dismiss()
                    } catch { self.error = "Page too large to insert. Try a smaller PDF." }
                }
            }
            if !error.isEmpty { Text(error) }
        }
        .pageIdentity("WordPageObject").navigationTitle("PDF page")
        .fileImporter(isPresented:$choosing,allowedContentTypes:[.pdf]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let handle = try FileHandle(forReadingFrom:url)
                defer { try? handle.close() }
                guard let bytes = try handle.read(upToCount:25_000_001), bytes.count <= 25_000_000,
                      let document = PDFDocument(data:bytes), !document.isLocked, document.allowsCopying,
                      (1...250).contains(document.pageCount) else { throw OfficeIssue.incompatible }
                number = 1
                pdf = document
                caption = ""
                error = ""
            } catch { self.error = "Choose an unlocked PDF that permits copying, up to 25 MB and 250 pages." }
        }
    }
}
