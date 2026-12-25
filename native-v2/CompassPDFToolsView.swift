import SwiftUI
import PDFKit
import UniformTypeIdentifiers

struct CompassTextDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

struct CompassPDFToolsView: View {
    @State private var importing = false
    @State private var exporting = false
    @State private var busy = false
    @State private var extracted = ""
    @State private var status = "Choose a text-based PDF. Processing stays on this iPhone."
    @State private var output = CompassTextDocument(text: "")
    var body: some View {
        List {
            Section("Private PDF reader") {
                Text(status).font(.footnote).foregroundStyle(.secondary)
                Button {
                    importing = true
                } label: {
                    Label("Choose PDF", systemImage: "doc")
                }
                .disabled(busy)
                if !extracted.isEmpty {
                    LabeledContent("Extracted characters", value: extracted.count.formatted())
                    Button {
                        output = CompassTextDocument(text: extracted)
                        exporting = true
                    } label: {
                        Label("Export extracted text", systemImage: "square.and.arrow.up")
                    }
                    Button("Clear preview", role: .destructive) { extracted = "" }
                }
            }
            if !extracted.isEmpty {
                Section("Extracted text preview") {
                    Text(String(extracted.prefix(12000)))
                        .textSelection(.enabled)
                }
            }
            Section("Limits") {
                Text("Local text extraction only. Maximum file size: 15 MB. Maximum pages: 100. Scanned image PDFs need OCR and are not recognized by this tool. Exported text is unencrypted.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("PDF tools")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                guard values.isRegularFile == true, let size = values.fileSize,
                      size <= 15 * 1024 * 1024,
                      let document = PDFDocument(url: url), !document.isLocked else {
                    status = "The PDF is locked, oversized or unsupported."
                    return
                }
                var text = ""
                for index in 0..<min(document.pageCount, 100) {
                    guard let page = document.page(at: index), let pageText = page.string else { continue }
                    let remaining = 120000 - text.count
                    guard remaining > 0 else { break }
                    text += "Page \(index + 1)\n" + String(pageText.prefix(remaining)) + "\n\n"
                }
                extracted = String(text.prefix(120000))
                status = extracted.isEmpty ? "No selectable text found. Scanned PDFs need OCR." : "Text extracted locally. Review before exporting."
            } catch {
                status = "PDF selection or reading failed."
            }
        }
        .fileExporter(isPresented: $exporting, document: output, contentType: .plainText,
                      defaultFilename: "Compass-PDF-text") { result in
            switch result {
            case .success: status = "Text exported. The TXT file is not encrypted."
            case .failure: status = "Text export cancelled or failed."
            }
        }
    }
}
