import SwiftUI
import UniformTypeIdentifiers

struct OfficeFile: FileDocument {
    static let docx = UTType(filenameExtension: "docx") ?? .data
    static let xlsx = UTType(filenameExtension: "xlsx") ?? .data
    static var readableContentTypes: [UTType] { [docx, xlsx, .commaSeparatedText] }
    let data: Data
    init(_ data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw OfficeIssue.incompatible }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct OfficeDesk: View {
    @State private var word = false
    @State private var rich: [OfficeParagraph]?
    @State private var layout = WordLayout()
    @State private var flatten = false
    @State private var formatTitle = false
    @State private var find = ""
    @State private var replacement = ""
    @State private var replacing = false
    @State private var previousText: String?
    @State private var text = ""
    @State private var sheets = [OfficeSheet()]
    @State private var page = 0
    @State private var newName = ""
    @State private var rename = false
    @State private var remove = false
    @State private var selected = 0
    @State private var filling = false
    @State private var rangeEnd = ""
    @State private var asking = false
    @State private var importing = false
    @State private var exporting = false
    @State private var file: OfficeFile?
    @State private var openedWord:Data?
    @State private var openedSheet:Data?
    @State private var openedBlocks = [OfficeParagraph]()
    @State private var openedLayout = WordLayout()
    @State private var openedPages = [OfficeSheet]()
    @State private var type = OfficeFile.xlsx
    @State private var status = ""
    @State private var busy = false
    @Environment(\.scenePhase) private var phase
    @State private var recovered = false
    @State private var discard = false
    @State private var lastSaved:OfficeCheckpoint?
    private var fileURL:URL { DeviceEnvelope.file("office-workspace-v1") }
    private var checkpoint:OfficeCheckpoint {
        OfficeCheckpoint(word:word,rich:rich,layout:layout,formatTitle:formatTitle,text:text,
            sheets:sheets,page:page,selected:selected,openedWord:openedWord,openedSheet:openedSheet,
            openedBlocks:openedBlocks,openedLayout:openedLayout,openedPages:openedPages)
    }
    private func restoreOffice() {
        guard !recovered else { return }
        do {
            if let draft = try DeviceEnvelope.load(OfficeCheckpoint.self,from:fileURL) {
                guard draft.valid else { throw CocoaError(.fileReadCorruptFile) }
                word = draft.word; rich = draft.rich; layout = draft.layout
                formatTitle = draft.formatTitle; text = draft.text
                sheets = draft.sheets; page = draft.page; selected = draft.selected
                openedWord = draft.openedWord; openedSheet = draft.openedSheet
                openedBlocks = draft.openedBlocks; openedLayout = draft.openedLayout
                openedPages = draft.openedPages
                lastSaved = draft
                status = "Recovered local work. Export to update a file."
            } else { lastSaved = checkpoint }
            recovered = true
        } catch { status = "Office recovery unavailable. Autosave paused. Export your work before leaving." }
    }
    private func persistOffice() {
        guard recovered else { return }
        let current = checkpoint
        guard current != lastSaved,current.valid else { return }
        do {
            try DeviceEnvelope.save(current,to:fileURL)
            lastSaved = current
        } catch { status = "Local autosave failed. Export a copy before leaving." }
    }
    private func discardOffice() {
        do {
            try DeviceEnvelope.remove(fileURL)
            rich = nil; text = ""; formatTitle = false; previousText = nil; layout = WordLayout()
            sheets = [OfficeSheet()]; page = 0; selected = 0
            openedWord = nil; openedSheet = nil; openedLayout = WordLayout()
            openedBlocks = []; openedPages = []
            lastSaved = checkpoint; recovered = true
            status = "Local working copies cleared."
        } catch { status = "Unable to remove working copies." }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Workspace", selection: $word) {
                Text("Sheet").tag(false)
                Text("Document").tag(true)
            }.pickerStyle(.segmented)
            HStack {
                Button(role:.destructive) { discard = true } label: { Image(systemName:"trash") }
                    .accessibilityLabel("Clear both local working copies")
                    .confirmationDialog("Remove this phone’s working document and workbook? Exported files are unchanged.",isPresented:$discard,titleVisibility:.visible) {
                        Button("Clear both working copies",role:.destructive) { discardOffice() }
                    }
                Button("Open copy") { asking = true }
                Spacer()
                Button(word ? "Save DOCX" : "Save XLSX") { save(csv: false) }
                if !word { Button("Save CSV") { save(csv: true) } }
            }
            Text(word ? "Unchanged DOCX copies preserve original bytes. Edited copies use one layout. Floating objects, tracked changes, footnotes, complex styles and macros may be lost." : "Unchanged XLSX copies preserve original bytes. Edited copies support numeric formulas and basic styles. Charts, merged worksheet cells, conditional formats, filters and macros may be lost.")
                .font(.caption).foregroundStyle(.secondary)
            if !status.isEmpty { Text(status).font(.caption) }
            if word {
                if rich != nil {
                    Button("Convert to plain text") { flatten = true }
                        .confirmationDialog("Flatten tables to text and discard pictures, layout and styles?",isPresented:$flatten,titleVisibility:.visible) {
                            Button("Remove styles",role:.destructive) { rich = nil; formatTitle = false; layout = WordLayout() }
                        }
                    ParagraphList(paragraphs:Binding(get:{ rich ?? [] },set:{ value in
                        rich = value; text = value.map(\.text).joined(separator:"\n")
                    }),layout:$layout)
                } else {
                documentTools
                TextEditor(text: Binding(get: { text }, set: { text = $0; previousText = nil })).accessibilityLabel("Document text").fridayLens(.control)
                }
            } else {
                worksheetControls
                formatBar
                HStack {
                    Text(OfficeSheet.address(selected)).foregroundStyle(.yellow).fridayLens()
                    TextField("Value or formula", text: cellBinding(page, selected))
                        .textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
                }
                Text("Try =ROUND(SUM(A1:A5)*1.08,2). Link tabs with =SUM('My Sheet'!A1:A5). CSV exports values only.")
                    .font(.caption)
                grid
            }
        }
        .onAppear { restoreOffice() }
        .task(id:checkpoint) {
            do { try await Task.sleep(for:.seconds(1)) } catch { return }
            persistOffice()
        }
        .onChange(of:phase) { _,value in if value != .active { persistOffice() } }
        .onDisappear { persistOffice() }
        .padding().pageIdentity("OfficeDesk").navigationTitle("Office")
        .disabled(busy)
        .confirmationDialog("Opening a file replaces the current editor contents. Save first to keep edits.", isPresented: $asking, titleVisibility: .visible) {
            Button("Choose file", role: .destructive) { importing = true }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: word ? [OfficeFile.docx] : [OfficeFile.xlsx, .commaSeparatedText]) { result in
            do { open(try result.get()) } catch { status = error.localizedDescription }
        }
        .fileExporter(isPresented: $exporting, document: file, contentType: type, defaultFilename: "Compass") { result in
            do { status = "Saved " + (try result.get()).lastPathComponent }
            catch { status = error.localizedDescription }
            file = nil
        }
    }

    private var documentTools: some View {
        HStack {
            Menu("Document tools") {
                Button("Layout, tables, pictures and fields") {
                    guard text.utf8.count <= 300_000, text.filter({$0 == "\n"}).count < 5000 else {
                        status = "Document too large."; return
                    }
                    rich = OfficeParagraph.plain(text,title:formatTitle); previousText = nil
                }
                Toggle("Bold 18 pt first line in DOCX", isOn: $formatTitle)
                Button("Find and replace") { replacing = true }
                Menu("Append template") {
                    Button("Meeting minutes") { appendTemplate("Meeting minutes\nDate • " + Date.now.formatted() + "\nParticipants\n\nDiscussion\n\nDecisions\n\nActions • owner • due date\n") }
                    Button("Research brief") { appendTemplate("Research brief\nQuestion\n\nSources and dates\n\nFindings\n\nLimitations\n\nNext steps\n") }
                    Button("Project outline") { appendTemplate("Project outline\nObjective\n\nScope\n\nMilestones\n\nBudget\n\nRisks\n") }
                }
                if let previousText {
                    Button("Undo last bulk edit") { text = previousText; self.previousText = nil }
                }
            }
            Spacer()
            Text("\(text.split(whereSeparator: { $0.isWhitespace }).count) words • \(text.count) characters").fridayLens()
                .font(.caption).foregroundStyle(.secondary)
        }
        .orbitSheet(isPresented: $replacing) {
            NavigationStack {
                CompassForm {
                    TextField("Find exact text", text: $find).guideField("Find exact text",empty:find.isEmpty)
                    TextField("Replace with", text: $replacement).guideField("Replace with",empty:replacement.isEmpty)
                    let count = find.isEmpty ? 0 : text.components(separatedBy: find).count - 1
                    Text("\(count) matches • case sensitive").fridayLens()
                    if count > 0, let first = text.range(of: find) {
                        Text(String(text[..<first.lowerBound].suffix(60)) + replacement + String(text[first.upperBound...].prefix(60)))
                    }
                    Button("Replace all \(count) matches") {
                        previousText = text
                        text = text.replacingOccurrences(of: find, with: replacement)
                        replacing = false
                    }.disabled(count == 0 || replacement.utf8.count > 300_000 / max(1,count))
                }
                .pageIdentity("OfficeDesk").navigationTitle("Find and replace")
                .toolbar { Button("Cancel") { replacing = false } }
            }
        }
    }

    private func appendTemplate(_ value: String) {
        previousText = text
        text += (text.isEmpty ? "" : "\n\n") + value
    }

    private func addPage(_ template: String) {
        guard sheets.count < OfficeSheet.maximumSheets else { return }
        var tab = OfficeSheet()
        if template == "Copy" { tab = sheets[page] }
        if template == "Budget" {
            tab.cells[0...3] = ["Category","Planned","Actual","Remaining"]
            for row in 2...20 { tab.cells[(row-1)*OfficeSheet.width+3] = "=B\(row)-C\(row)" }
            tab.cells[520...523] = ["Totals","=SUM(B2:B20)","=SUM(C2:C20)","=B21-C21"]
        }
        if template == "Project tracker" {
            tab.cells[0...5] = ["Milestone","Owner","Due","Status","Estimated hours","Actual hours"]
            tab.cells[1274] = "Totals"
            tab.cells[1278] = "=SUM(E2:E49)"
            tab.cells[1279] = "=SUM(F2:F49)"
        }
        var index = 1
        while sheets.contains(where: { $0.name.lowercased() == "\(template) \(index)".lowercased() }) { index += 1 }
        tab.name = "\(template) \(index)"
        sheets.append(tab)
        page = sheets.count - 1
        selected = 0
    }

    private func cellBinding(_ tab: Int, _ cell: Int) -> Binding<String> {
        Binding(get: {
            guard sheets.indices.contains(tab) else { return "" }
            return sheets[tab].cells[cell]
        }, set: { value in
            guard sheets.indices.contains(tab) else { return }
            if value.hasPrefix("0"), value.count > 1, !value.hasPrefix("0.") {
                sheets[tab].literal.insert(cell)
            } else { sheets[tab].literal.remove(cell) }
            sheets[tab].cells[cell] = value
        })
    }

    private var formatBar: some View {
        HStack {
            Menu("Format • " + (sheets[page].formats[selected] ?? .general).title) {
                ForEach(OfficeSheet.Format.allCases,id:\.rawValue) { f in
                    Button(f.title) {
                        if f == .general { sheets[page].formats.removeValue(forKey:selected) }
                        else { sheets[page].formats[selected] = f }
                    }
                }
                Button("Fill rectangular range…") { rangeEnd = ""; filling = true }
                Button("Copy format down column") {
                    let style = sheets[page].formats[selected], strong = sheets[page].bold.contains(selected)
                    for i in stride(from:selected+OfficeSheet.width,to:OfficeSheet.capacity,by:OfficeSheet.width) {
                        sheets[page].formats[i] = style
                        if strong { sheets[page].bold.insert(i) } else { sheets[page].bold.remove(i) }
                    }
                }
            }
            Button {
                if !sheets[page].bold.insert(selected).inserted { sheets[page].bold.remove(selected) }
            } label: { Image(systemName:"bold") }
                .accessibilityLabel("Bold cell")
                .accessibilityValue(sheets[page].bold.contains(selected) ? "On" : "Off")
            Spacer()
            Menu("Functions") {
                ForEach(["SUM","AVERAGE","COUNT","MIN","MAX","PRODUCT","MEDIAN","SUMSQ","STDEV","STDEVP","VAR","VARP"],id:\.self) { name in
                    Button(name + " above") {
                        let start = OfficeSheet.address(selected % OfficeSheet.width), end = OfficeSheet.address(selected-OfficeSheet.width)
                        cellBinding(page,selected).wrappedValue = "=\(name)(\(start):\(end))"
                    }.disabled(selected < OfficeSheet.width || !sheets[page].cells[selected].isEmpty)
                }
                Menu("Reference another sheet") {
                    ForEach(sheets.indices,id:\.self) { i in
                        if i != page {
                            Button(sheets[i].name + " • " + OfficeSheet.address(selected)) {
                                let name = sheets[i].name.replacingOccurrences(of:"'",with:"''")
                                cellBinding(page,selected).wrappedValue = "='\(name)'!" + OfficeSheet.address(selected)
                            }.disabled(!sheets[page].cells[selected].isEmpty)
                        }
                    }
                }.disabled(sheets.count < 2)
                Menu("Numeric lookup examples") {
                    ForEach(["=VLOOKUP(10,A1:C20,3,0)","=MATCH(10,A1:A20,0)","=INDEX(A1:C20,2,3)","=SUMPRODUCT(A1:A20,B1:B20)"],id:\.self) { formula in
                        Button(formula) { cellBinding(page,selected).wrappedValue = formula }
                            .disabled(!sheets[page].cells[selected].isEmpty)
                    }
                }
                Menu("Conditional examples") {
                    ForEach(["=COUNTIFS(A1:A5,\">0\",B1:B5,\"<100\")","=SUMIFS(C1:C5,A1:A5,\">0\",B1:B5,\"<=5\")","=AVERAGEIFS(B1:B5,A1:A5,\">0\")","=IF(A1>=10,1,0)","=SUMIF(A1:A5,\">0\",B1:B5)","=COUNTIF(A1:A5,\"<5\")","=AVERAGEIF(A1:A5,\">0\")"],id:\.self) { formula in
                        Button(formula) { cellBinding(page,selected).wrappedValue = formula }
                            .disabled(!sheets[page].cells[selected].isEmpty)
                    }
                }
                Text("Also available • ABS, INT, POWER, SQRT, ROUND and MOD")
            }
        }.font(.subheadline)
        .alert("Fill from \(OfficeSheet.address(selected))",isPresented:$filling) {
            TextField("Bottom-right cell, e.g. D10",text:$rangeEnd).guideField("Bottom-right cell, e.g. D10",empty:rangeEnd.isEmpty)
            Button("Fill empty cells and format") { fill(style:false) }
            Button("Format only") { fill(style:true) }
            Button("Cancel",role:.cancel) {}
        } message: {
            Text("Relative formula references shift. Use $A$1 for a fixed address. Formatting replaces styles across the rectangle.")
        }
    }

    private func fill(style:Bool) {
        do {
            guard let end = OfficeSheet.index(rangeEnd.uppercased()) else { throw OfficeIssue.formula }
            let source = sheets
            try sheets[page].fill(from:selected,through:end,onlyStyle:style,workbook:source)
            status = "Range filled."
        } catch { status = "Nothing changed. Use a valid range through Z2000, empty destinations and valid formula references." }
    }

    private var worksheetControls: some View {
        HStack {
            Picker("Worksheet", selection: $page) {
                ForEach(sheets.indices, id: \.self) { index in
                    Text(sheets[index].name).tag(index)
                }
            }.pickerStyle(.menu)
            Spacer()
            Button {
                var number = 1
                while sheets.contains(where: { $0.name.lowercased() == "sheet\(number)" }) { number += 1 }
                sheets.append(OfficeSheet(name: "Sheet\(number)"))
                page = sheets.count - 1
                selected = 0
            } label: { Image(systemName: "plus.rectangle.on.rectangle") }
            .disabled(sheets.count >= OfficeSheet.maximumSheets)
            .accessibilityLabel("Add sheet")
            Menu {
                Menu("Add worksheet") {
                    Button("Duplicate active sheet") { addPage("Copy") }
                    Button("Budget template") { addPage("Budget") }
                    Button("Project tracker template") { addPage("Project tracker") }
                }.disabled(sheets.count >= OfficeSheet.maximumSheets)
                Button("Next formula error") {
                    let indexes = Array((selected+1)..<OfficeSheet.capacity) + Array(0...selected)
                    if let i = indexes.first(where: { sheets[page].display($0,workbook:sheets) == "#ERROR" }) {
                        selected = i
                        status = "Review " + OfficeSheet.address(i)
                    } else { status = "No formula errors on this sheet." }
                }
                Button("Rename sheet") {
                    newName = sheets[page].name
                    rename = true
                }
                Button("Move earlier") {
                    sheets.swapAt(page - 1, page)
                    page -= 1
                }.disabled(page == 0)
                Button("Move later") {
                    sheets.swapAt(page, page + 1)
                    page += 1
                }.disabled(page == sheets.count - 1)
                Button("Remove sheet", role: .destructive) { remove = true }.disabled(sheets.count <= 1)
            } label: { Label("Worksheet actions", systemImage: "ellipsis.circle") }
        }
        .onChange(of: page) { _, _ in selected = 0 }
        .alert("Rename worksheet", isPresented: $rename) {
            TextField("Worksheet name", text: $newName).guideField("Worksheet name",empty:newName.isEmpty)
            Button("Rename") {
                let title = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard OfficeSheet.validName(title), !sheets.indices.contains(where: {
                    $0 != page && sheets[$0].name.lowercased() == title.lowercased()
                }) else {
                    status = "Choose a unique worksheet name up to 31 characters without brackets, slashes, colon, * or ?."
                    return
                }
                guard !isReferenced(sheets[page].name) else {
                    status = "Update formulas referencing this sheet before renaming it."
                    return
                }
                sheets[page].name = title
                status = ""
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Remove “\(sheets[page].name)” and its cells from this copy?", isPresented: $remove, titleVisibility: .visible) {
            Button("Remove worksheet", role: .destructive) {
                guard sheets.count > 1 else { return }
                guard !isReferenced(sheets[page].name) else {
                    status = "Update formulas referencing this sheet before removing it."
                    return
                }
                let old = page
                page = max(0, page - 1)
                selected = 0
                sheets.remove(at: old)
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func isReferenced(_ title:String) -> Bool {
        let plain = title.uppercased() + "!"
        let quoted = "'" + title.uppercased().replacingOccurrences(of:"'",with:"''") + "'!"
        return sheets.contains { sheet in
            sheet.cells.indices.contains { index in
                guard !sheet.literal.contains(index), sheet.cells[index].hasPrefix("=") else { return false }
                let formula = sheet.cells[index].uppercased()
                return formula.contains(quoted) || formula.contains(plain)
            }
        }
    }

    @State private var jump = ""
    private var grid: some View {
        ScrollViewReader { proxy in
        HStack {
            TextField("Go to cell • A1–Z2000",text:$jump).guideField("Go to cell • A1–Z2000",empty:jump.isEmpty).textInputAutocapitalization(.characters).autocorrectionDisabled()
            Button("Go") {
                guard let index = OfficeSheet.index(jump.uppercased()) else { status = "Enter a cell from A1 through Z2000."; return }
                selected = index
                status = ""
                proxy.scrollTo(index / OfficeSheet.width,anchor:.center)
                Task { @MainActor in
                    await Task.yield()
                    proxy.scrollTo(OfficeSheet.address(index),anchor:.center)
                }
            }
        }
        ScrollView([.vertical, .horizontal]) {
            LazyVStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 2) {
                    Text("").frame(width: 32)
                    ForEach(OfficeSheet.columns, id: \.self) { name in Text(name).frame(width: 100) }
                }
                ForEach(0..<OfficeSheet.rows, id: \.self) { row in
                    HStack(spacing: 2) {
                        Text(String(row + 1)).frame(width: 32)
                        ForEach(0..<OfficeSheet.width, id: \.self) { col in
                            let index = row * OfficeSheet.width + col
                            let value = sheets[page].formatted(index,workbook:sheets)
                            Button { selected = index } label: {
                                Text(value).bold(sheets[page].bold.contains(index)).lineLimit(1).frame(width: 100, height: 44)
                                    .background(index == selected ? Color.yellow.opacity(0.4) : Color.gray.opacity(0.2))
                            }.buttonStyle(.plain)
                            .accessibilityLabel(OfficeSheet.address(index) + " " + value)
                            .id(OfficeSheet.address(index))
                        }
                    }.id(row)
                }
            }
        }
        }
    }

    private func save(csv: Bool) {
        if !csv {
            let unchanged = word ? (layout == openedLayout && rich == openedBlocks) : sheets == openedPages
            if unchanged, let bytes = (word ? openedWord : openedSheet) {
                file = OfficeFile(bytes)
                type = word ? OfficeFile.docx : OfficeFile.xlsx
                status = "Saving the original file byte for byte. Original metadata and embedded content are retained."
                exporting = true
                return
            }
        }
        let source = text, values = sheets, active = page, document = word, styled = formatTitle, paragraphs = rich, paper = layout
        busy = true
        status = "Preparing file…"
        Task {
            defer { busy = false }
            do {
                let data = try await Task.detached {
                    let byteCount = document ? source.utf8.count : values[active].cells.reduce(0, { $0 + $1.utf8.count })
                    guard byteCount <= 300_000 else { throw OfficeIssue.tooLarge }
                    if csv { return try values[active].csv(workbook:values) }
                    return try OfficeXML.export(text: source, sheets: values, word: document, formatTitle: styled, styled: paragraphs, layout: paper)
                }.value
                type = document ? OfficeFile.docx : csv ? .commaSeparatedText : OfficeFile.xlsx
                file = OfficeFile(data)
                status = ""
                exporting = true
            } catch { status = error.localizedDescription }
        }
    }

    private func open(_ url: URL) {
        let document = word
        busy = true
        status = "Reading copy…"
        Task {
            defer { busy = false }
            do {
                let result = try await Task.detached { () throws -> (String, [OfficeSheet], [OfficeParagraph], WordLayout, Data?) in
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let handle = try FileHandle(forReadingFrom: url)
                    defer { try? handle.close() }
                    guard let bytes = try handle.read(upToCount: 5_000_001), bytes.count <= 5_000_000 else { throw OfficeIssue.tooLarge }
                    if !document && url.pathExtension.lowercased() == "csv" {
                        guard bytes.count <= 300_000 else { throw OfficeIssue.tooLarge }
                        return ("", [try OfficeSheet.csv(bytes)], [], WordLayout(), nil)
                    }
                    let reader = OfficeReader()
                    try reader.read(bytes, word: document)
                    guard reader.text.utf8.count <= 300_000 else { throw OfficeIssue.tooLarge }
                    return (reader.text, reader.sheets, reader.document, reader.layout, bytes)
                }.value
                if document {
                    previousText = nil; formatTitle = false
                    text = result.0
                    rich = result.2
                    layout = result.3
                    openedBlocks = result.2
                    openedLayout = result.3
                    openedWord = result.4
                    status = "Opened editable blocks. Save as a new copy."
                } else {
                    guard !result.1.isEmpty else { throw OfficeIssue.incompatible }
                    page = 0
                    selected = 0
                    sheets = result.1
                    openedPages = result.1
                    openedSheet = result.4
                    status = "Opened \(sheets.count) worksheet(s). Fix #ERROR formulas before saving XLSX."
                }
            } catch { status = error.localizedDescription }
        }
    }
}
