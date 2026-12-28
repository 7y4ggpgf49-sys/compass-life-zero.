import SwiftUI
import UIKit
import PhotosUI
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
                TextField("Field name",text:$field).textInputAutocapitalization(.never).autocorrectionDisabled()
                TextField("Replacement",text:$replacement,axis:.vertical)
                Button("Use today’s date") { replacement = Date.now.formatted(date:.long,time:.omitted) }
                Button("Review replacements") { merge(apply:false) }
            }
            NavigationLink("Mail merge from CSV") {
                WordMailMerge(template:paragraphs,layout:layout)
            }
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
            Menu("Sort rows by column") {
                ForEach(0..<count,id:\.self) { column in
                    Menu("Column \(column + 1)") {
                        Button("Ascending") { sort(column,ascending:true) }
                        Button("Descending") { sort(column,ascending:false) }
                    }
                }
            }
            .disabled(rows.count <= (draft.headerRow ? 2 : 1))
            Button("Add row") { let cells = Array(repeating:"",count:count); draft.table?.append(cells) }.disabled(rows.count >= 50)
            Button("Add column") { draft.table = rows.map { $0 + [""] } }.disabled(count >= 8)
            Button("Remove last column",role:.destructive) { draft.table = rows.map { Array($0.dropLast()) } }.disabled(count <= 1)
        }
        ForEach(rows.indices,id:\.self) { i in
            Section("Row \(i+1)") {
                ForEach(0..<count,id:\.self) { j in
                    TextField("Column \(j+1)",text:Binding(get:{
                        guard rows.indices.contains(i), rows[i].indices.contains(j) else { return "" }
                        return rows[i][j]
                    },set:{ text in
                        guard rows.indices.contains(i), rows[i].indices.contains(j) else { return }
                        draft.table?[i][j] = text
                    }),axis:.vertical)
                }
                Button("Duplicate row") {
                    let copy = rows[i]
                    draft.table?.insert(copy,at:i+1)
                }.disabled(rows.count >= 50)
                Button("Move row up") { draft.table?.swapAt(i,i-1) }.disabled(i == 0)
                Button("Remove this row",role:.destructive) { draft.table?.remove(at:i) }.disabled(rows.count <= 1)
            }
        }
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
        Stepper("Heading level • \(draft.heading == 0 ? "Body" : String(draft.heading))",value:$draft.heading,in:0...9)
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
        Form {
            Section("One letter per row") {
                Text("Add fields such as {{name}} to the body of the template. Paste comma-separated rows with matching column names or open a CSV from Files. Up to 49 recipients and 8 columns.")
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
        .navigationTitle("Mail merge")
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
