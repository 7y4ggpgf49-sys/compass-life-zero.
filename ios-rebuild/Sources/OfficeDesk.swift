import SwiftUI
import UniformTypeIdentifiers

private struct OfficeFile: FileDocument {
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
    @State private var text = ""
    @State private var sheets = [OfficeSheet()]
    @State private var page = 0
    @State private var newName = ""
    @State private var rename = false
    @State private var remove = false
    @State private var selected = 0
    @State private var asking = false
    @State private var importing = false
    @State private var exporting = false
    @State private var file: OfficeFile?
    @State private var type = OfficeFile.xlsx
    @State private var status = ""
    @State private var busy = false
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Workspace", selection: $word) {
                Text("Sheet").tag(false)
                Text("Document").tag(true)
            }.pickerStyle(.segmented)
            HStack {
                Button("Open copy") { asking = true }
                Spacer()
                Button(word ? "Save DOCX" : "Save XLSX") { save(csv: false) }
                if !word { Button("Save CSV") { save(csv: true) } }
            }
            Text("Save a copy before leaving. Plain paragraphs or up to 8 visible sheets of 50 × 8 cells. Formatting, charts and macros are omitted.")
                .font(.caption).foregroundStyle(.secondary)
            if !status.isEmpty { Text(status).font(.caption) }
            if word {
                TextEditor(text: $text).accessibilityLabel("Document text")
            } else {
                worksheetControls
                HStack {
                    Text(OfficeSheet.address(selected)).foregroundStyle(.yellow)
                    TextField("Value or formula", text: cellBinding(page, selected))
                        .textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
                }
                Text("Try =A1+B1, =A1*2 or =SUM(A1:A5) over numbers. Use same-sheet references. CSV saves only the active sheet’s results and escapes formula-like text.")
                    .font(.caption)
                grid
            }
        }
        .padding().navigationTitle("Office")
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

    private func cellBinding(_ tab: Int, _ cell: Int) -> Binding<String> {
        Binding(get: {
            guard sheets.indices.contains(tab) else { return "" }
            return sheets[tab].cells[cell]
        }, set: { value in
            guard sheets.indices.contains(tab) else { return }
            sheets[tab].literal.remove(cell)
            sheets[tab].cells[cell] = value
        })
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
            TextField("Worksheet name", text: $newName)
            Button("Rename") {
                let title = newName.trimmingCharacters(in: .whitespacesAndNewlines)
                guard OfficeSheet.validName(title), !sheets.indices.contains(where: {
                    $0 != page && sheets[$0].name.lowercased() == title.lowercased()
                }) else {
                    status = "Choose a unique worksheet name up to 31 characters without brackets, slashes, colon, * or ?."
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
                let old = page
                page = max(0, page - 1)
                selected = 0
                sheets.remove(at: old)
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var grid: some View {
        ScrollView([.vertical, .horizontal]) {
            LazyVStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 2) {
                    Text("").frame(width: 32)
                    ForEach(OfficeSheet.columns, id: \.self) { name in Text(name).frame(width: 100) }
                }
                ForEach(0..<50, id: \.self) { row in
                    HStack(spacing: 2) {
                        Text(String(row + 1)).frame(width: 32)
                        ForEach(0..<8, id: \.self) { col in
                            let index = row * 8 + col
                            let value = sheets[page].display(index)
                            Button { selected = index } label: {
                                Text(value).lineLimit(1).frame(width: 100, height: 44)
                                    .background(index == selected ? Color.yellow.opacity(0.4) : Color.gray.opacity(0.2))
                            }.buttonStyle(.plain)
                            .accessibilityLabel(OfficeSheet.address(index) + " " + value)
                        }
                    }
                }
            }
        }
    }

    private func save(csv: Bool) {
        let source = text, values = sheets, active = page, document = word
        busy = true
        status = "Preparing file…"
        Task {
            defer { busy = false }
            do {
                let data = try await Task.detached {
                    let byteCount = document ? source.utf8.count : values[active].cells.reduce(0, { $0 + $1.utf8.count })
                    guard byteCount <= 300_000 else { throw OfficeIssue.tooLarge }
                    if csv { return try values[active].csv() }
                    return try OfficeXML.export(text: source, sheets: values, word: document)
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
                let result = try await Task.detached { () throws -> (String, [OfficeSheet]) in
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let handle = try FileHandle(forReadingFrom: url)
                    defer { try? handle.close() }
                    guard let bytes = try handle.read(upToCount: 5_000_001), bytes.count <= 5_000_000 else { throw OfficeIssue.tooLarge }
                    if !document && url.pathExtension.lowercased() == "csv" {
                        guard bytes.count <= 300_000 else { throw OfficeIssue.tooLarge }
                        return ("", [try OfficeSheet.csv(bytes)])
                    }
                    let reader = OfficeReader()
                    try reader.read(bytes, word: document)
                    guard reader.text.utf8.count <= 300_000 else { throw OfficeIssue.tooLarge }
                    return (reader.text, reader.sheets)
                }.value
                if document {
                    text = result.0
                    status = "Opened a plain-text copy."
                } else {
                    guard !result.1.isEmpty else { throw OfficeIssue.incompatible }
                    page = 0
                    selected = 0
                    sheets = result.1
                    status = "Opened \(sheets.count) worksheet(s). Fix #ERROR formulas before saving XLSX."
                }
            } catch { status = error.localizedDescription }
        }
    }
}
