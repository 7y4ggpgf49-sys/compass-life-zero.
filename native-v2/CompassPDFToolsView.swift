import SwiftUI
import UIKit
import PDFKit
import UniformTypeIdentifiers
import Vision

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

struct CompassPDFDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.pdf] }
    let data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents,
              contents.count <= 15 * 1024 * 1024 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct CompassPDFToolsView: View {
    @State private var importing = false
    @State private var exporting = false
    @State private var exportingAnnotatedPDF = false
    @State private var busy = false
    @State private var sourcePDF: PDFDocument?
    @State private var annotationText = ""
    @State private var selectedPage = 1
    @State private var extracted = ""
    @State private var searchText = ""
    @State private var ocrLanguage = "en-US"
    @State private var ocrQuality = "Accurate"
    @State private var languageCorrection = true
    @State private var status = "Choose a PDF. Text extraction and OCR run locally on this iPhone."
    @State private var output = CompassTextDocument(text: "")

    private var wordCount: Int { extracted.split(whereSeparator: \.isWhitespace).count }
    private var extractedPageCount: Int {
        extracted.components(separatedBy: .newlines).filter { $0.hasPrefix("Page ") }.count
    }
    private var matchingLines: [String] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return [] }
        return extracted.components(separatedBy: .newlines)
            .filter { $0.localizedCaseInsensitiveContains(query) }
            .prefix(100).map { $0 }
    }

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
                    LabeledContent("Words", value: wordCount.formatted())
                    LabeledContent("Pages represented", value: extractedPageCount.formatted())
                    TextField("Search extracted text", text: $searchText)
                    if !searchText.isEmpty {
                        HStack {
                            Text("\(matchingLines.count) matching lines")
                                .font(.caption).foregroundStyle(.secondary)
                            Spacer()
                            Button("Clear search") { searchText = "" }.font(.caption)
                        }
                    }
                    Button {
                        output = CompassTextDocument(text: extracted)
                        exporting = true
                    } label: {
                        Label("Export extracted text", systemImage: "square.and.arrow.up")
                    }
                    Button("Clear preview", role: .destructive) { extracted = "" }
                }
            }
            if !matchingLines.isEmpty {
                Section("Search matches") {
                    ForEach(Array(matchingLines.enumerated()), id: \.offset) { _, line in
                        Text(line).textSelection(.enabled)
                    }
                }
            }
            if let sourcePDF {
                Section("PDF annotations") {
                    Stepper("Page \(selectedPage) of \(max(1, sourcePDF.pageCount))",
                            value: $selectedPage, in: 1...max(1, sourcePDF.pageCount))
                    TextField("Note to add to this page", text: $annotationText, axis: .vertical)
                        .lineLimit(2...5)
                    Button("Add note annotation") { addAnnotation() }
                        .disabled(annotationText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Button {
                        exportingAnnotatedPDF = true
                    } label: {
                        Label("Export annotated PDF", systemImage: "square.and.arrow.up")
                    }
                    .disabled(sourcePDF.dataRepresentation() == nil)
                    Text("Annotations are added as PDF note text on the selected page. The original file is kept unchanged until you export a new copy.")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if !extracted.isEmpty {
                Section("Extracted text preview") {
                    Text(String(extracted.prefix(12000))).textSelection(.enabled)
                }
            }
            Section("OCR settings") {
                Picker("Recognition language", selection: $ocrLanguage) {
                    Text("English").tag("en-US")
                    Text("Spanish").tag("es-ES")
                    Text("French").tag("fr-FR")
                    Text("German").tag("de-DE")
                }
                Picker("OCR speed", selection: $ocrQuality) {
                    Text("Accurate").tag("Accurate")
                    Text("Fast").tag("Fast")
                }
                Toggle("Language correction", isOn: $languageCorrection)
            }
            Section("Processing limits") {
                Text("Maximum file size: 15 MB. Maximum pages: 100 for selectable text and 20 for OCR. OCR uses Apple's on-device Vision framework. Exported text is unencrypted.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("PDF tools")
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf]) { result in
            Task { await processPDF(result) }
        }
        .fileExporter(isPresented: $exporting, document: output, contentType: .plainText,
                      defaultFilename: "Compass-PDF-text") { result in
            switch result {
            case .success: status = "Text exported. The TXT file is not encrypted."
            case .failure: status = "Text export cancelled or failed."
            }
        }
        .fileExporter(isPresented: $exportingAnnotatedPDF,
                      document: CompassPDFDocument(data: sourcePDF?.dataRepresentation() ?? Data()),
                      contentType: .pdf, defaultFilename: "Compass-annotated") { result in
            switch result {
            case .success: status = "Annotated PDF exported as a separate copy."
            case .failure: status = "Annotated PDF export failed or was cancelled."
            }
        }
    }

    @MainActor
    private func processPDF(_ result: Result<[URL], Error>) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            guard let url = try result.get().first else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
            guard values.isRegularFile == true, let size = values.fileSize,
                  size <= 15 * 1024 * 1024 else {
                status = "The PDF is locked, oversized or unsupported."
                return
            }
            let sourceData = try Data(contentsOf: url, options: [.mappedIfSafe])
            guard let document = PDFDocument(data: sourceData), !document.isLocked,
                  document.pageCount > 0 else {
                status = "The PDF is locked, oversized or unsupported."
                return
            }

            sourcePDF = document
            selectedPage = 1
            annotationText = ""
            var text = ""
            let pageLimit = min(document.pageCount, 100)
            for index in 0..<pageLimit {
                guard let page = document.page(at: index) else { continue }
                let pageText = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                if !pageText.isEmpty {
                    text += "Page \(index + 1)\n" + pageText + "\n\n"
                }
                if text.count >= 120000 { break }
            }

            if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                status = "No selectable text found. Running on-device OCR on up to 20 pages."
                let ocr = try await recognizeScannedPages(
                    document,
                    pageCount: min(document.pageCount, 20),
                    language: ocrLanguage,
                    quality: ocrQuality,
                    correction: languageCorrection
                )
                text = ocr
            }
            extracted = String(text.prefix(120000))
            status = extracted.isEmpty
                ? "No readable text found. The scan may be blank, low quality or unsupported."
                : "Extraction complete. Review OCR output for recognition errors before use."
        } catch {
            status = "PDF selection or processing failed."
        }
    }

    private func addAnnotation() {
        let clean = annotationText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, clean.count <= 2000,
              let document = sourcePDF,
              selectedPage > 0, selectedPage <= document.pageCount,
              let page = document.page(at: selectedPage - 1) else {
            status = "Enter a note under 2,000 characters and select a valid page."
            return
        }
        let bounds = page.bounds(for: .mediaBox)
        let annotation = PDFAnnotation(
            bounds: CGRect(x: 36, y: 36, width: max(120, bounds.width - 72), height: 72),
            forType: .freeText, withProperties: nil
        )
        annotation.contents = clean
        annotation.font = UIFont.systemFont(ofSize: 12)
        annotation.fontColor = .label
        annotation.color = UIColor.systemYellow.withAlphaComponent(0.22)
        page.addAnnotation(annotation)
        annotationText = ""
        status = "Note annotation added to page \(selectedPage). Export a new PDF copy to keep the change."
    }

    private func recognizeScannedPages(
        _ document: PDFDocument,
        pageCount: Int,
        language: String,
        quality: String,
        correction: Bool
    ) async throws -> String {
        var output = ""
        for index in 0..<pageCount {
            try Task.checkCancellation()
            guard let page = document.page(at: index) else { continue }
            let bounds = page.bounds(for: .mediaBox)
            let scale = min(1800 / max(bounds.width, 1), min(1800 / max(bounds.height, 1), 2.5))
            let size = CGSize(width: max(1, bounds.width * scale), height: max(1, bounds.height * scale))
            guard let image = page.thumbnail(of: size, for: .mediaBox).cgImage else { continue }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = quality == "Fast" ? .fast : .accurate
            request.recognitionLanguages = [language]
            request.usesLanguageCorrection = correction
            request.minimumTextHeight = 0.006
            try VNImageRequestHandler(cgImage: image).perform([request])
            let lines = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            if !lines.isEmpty {
                output += "Page \(index + 1)\n" + lines.joined(separator: "\n") + "\n\n"
            }
            if output.count >= 120000 { break }
        }
        return output
    }
}
