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
    @State private var sheet = OfficeSheet()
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
            Text("Save to Files before leaving. Plain paragraphs or sheet1 data only. Formatting, charts and macros are omitted.")
                .font(.caption).foregroundStyle(.secondary)
            if !status.isEmpty { Text(status).font(.caption) }
            if word {
                TextEditor(text: $text).accessibilityLabel("Document text")
            } else {
                HStack {
                    Text(OfficeSheet.address(selected)).foregroundStyle(.yellow)
                    TextField("Value or formula", text: $sheet.cells[selected])
                        .textFieldStyle(.roundedBorder).autocorrectionDisabled().textInputAutocapitalization(.never)
                }
                Text("Try =A1+B1, =A1*2 or =SUM(A1:A5) over numbers. CSV saves results and escapes formula-like text.")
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
                            let value = sheet.display(index)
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
        let source = text, values = sheet, document = word
        busy = true
        status = "Preparing file…"
        Task {
            defer { busy = false }
            do {
                let data = try await Task.detached {
                    let byteCount = document ? source.utf8.count : values.cells.reduce(0, { $0 + $1.utf8.count })
                    guard byteCount <= 300_000 else { throw OfficeIssue.tooLarge }
                    if csv { return try values.csv() }
                    return try OfficeXML.export(text: source, sheet: values, word: document)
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
                let result = try await Task.detached { () throws -> (String, OfficeSheet) in
                    let access = url.startAccessingSecurityScopedResource()
                    defer { if access { url.stopAccessingSecurityScopedResource() } }
                    let handle = try FileHandle(forReadingFrom: url)
                    defer { try? handle.close() }
                    guard let bytes = try handle.read(upToCount: 5_000_001), bytes.count <= 5_000_000 else { throw OfficeIssue.tooLarge }
                    if !document && url.pathExtension.lowercased() == "csv" {
                        guard bytes.count <= 300_000 else { throw OfficeIssue.tooLarge }
                        return ("", try OfficeSheet.csv(bytes))
                    }
                    let reader = OfficeReader()
                    try reader.read(bytes, word: document)
                    guard reader.text.utf8.count <= 300_000 else { throw OfficeIssue.tooLarge }
                    return (reader.text, reader.sheet)
                }.value
                if document { text = result.0 } else { sheet = result.1; selected = 0 }
                status = "Opened a copy. Unsupported formulas display #ERROR."
            } catch { status = error.localizedDescription }
        }
    }
}
