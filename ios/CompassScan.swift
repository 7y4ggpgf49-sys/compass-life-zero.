import SwiftUI
import PDFKit
import Vision
import UniformTypeIdentifiers

// Bounded, local English OCR. No network, external AI or automatic upload.
private enum ScanError: Error {
    case unreadable, tooLarge, unsupported, noText
}

struct CompassOCRDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    let data: Data
    init(_ text: String) { data = Data(text.utf8) }
    init(configuration: ReadConfiguration) throws {
        guard let bytes = configuration.file.regularFileContents else { throw ScanError.unreadable }
        data = bytes
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private func scanText(_ url: URL) throws -> String {
    let accessed = url.startAccessingSecurityScopedResource()
    defer { if accessed { url.stopAccessingSecurityScopedResource() } }
    let resource = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
    guard resource.isRegularFile == true, let size = resource.fileSize,
          size > 0, size <= 10 * 1024 * 1024 else { throw ScanError.tooLarge }
    guard let pdf = PDFDocument(url: url), !pdf.isLocked,
          pdf.pageCount > 0, pdf.pageCount <= 20 else { throw ScanError.unsupported }
    var blocks = ["Local PDF text and OCR extraction. Review recognition errors and original layout before relying on the output."]
    var total = 0
    for index in 0..<pdf.pageCount {
        try Task.checkCancellation()
        guard let page = pdf.page(at: index) else { throw ScanError.unreadable }
        let embedded = page.string?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        var text = embedded
        if embedded.isEmpty {
            let bounds = page.bounds(for: .mediaBox)
            guard bounds.width.isFinite, bounds.height.isFinite, bounds.width > 0, bounds.height > 0 else {
                throw ScanError.unsupported
            }
            let scale = min(3, 1800 / max(bounds.width, bounds.height))
            let image = page.thumbnail(of: CGSize(width: max(1,bounds.width * scale), height: max(1,bounds.height * scale)), for: .mediaBox)
            guard let cgImage = image.cgImage else { throw ScanError.unreadable }
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["en-US"]
            request.usesLanguageCorrection = true
            try VNImageRequestHandler(cgImage: cgImage).perform([request])
            text = (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
        }
        try Task.checkCancellation()
        total += text.count
        guard total <= 110_000 else { throw ScanError.tooLarge }
        blocks.append("Page \(index + 1)\(embedded.isEmpty ? " (OCR)" : " (embedded text)")\n\(text.isEmpty ? "[No text recognized]" : text)")
    }
    guard total > 0 else { throw ScanError.noText }
    return blocks.joined(separator: "\n\n")
}

@MainActor
final class CompassScanModel: ObservableObject {
    @Published private(set) var text = ""
    @Published private(set) var busy = false
    @Published private(set) var status = "Choose a PDF to read on this device."
    private var generation = 0
    private var worker: Task<String, Error>?

    func clear() {
        generation += 1
        worker?.cancel()
        worker = nil
        text = ""
        busy = false
        status = "Choose a PDF to read on this device."
    }

    func load(_ url: URL) async {
        clear()
        let ticket = generation
        busy = true
        status = "Reading PDF locally."
        let work = Task.detached(priority: .userInitiated) { try scanText(url) }
        worker = work
        do {
            let result = try await work.value
            guard generation == ticket else { return }
            text = result
            status = "Extraction complete. Review against the original PDF."
        } catch {
            if generation == ticket {
                status = "Unable to read this PDF. Use an unlocked file under 10 MB and 20 pages."
            }
        }
        if generation == ticket {
            worker = nil
            busy = false
        }
    }
}

struct CompassScanView: View {
    @ObservedObject var scan: CompassScanModel
    let isUnlocked: () -> Bool
    @State private var importing = false
    @State private var exporting = false
    @State private var exportFile: CompassOCRDocument?
    var body: some View {
        Section("Scanned PDF reader") {
            Text(scan.status).foregroundStyle(.secondary)
            Button("Choose PDF for local OCR") { importing = true }.disabled(scan.busy)
            if scan.busy || !scan.text.isEmpty { Button("Clear extraction") { scan.clear() } }
            if !scan.text.isEmpty {
                Text(String(scan.text.prefix(4000))).font(.footnote).textSelection(.enabled)
                Button("Export unencrypted text for review") {
                    exportFile = CompassOCRDocument(scan.text)
                    exporting = true
                }
            }
            Text("English OCR for image-only pages, up to 20 pages and 10 MB. Mixed pages use embedded text when present. Exported text is not encrypted; import into the web document workspace only if you choose.").font(.caption)
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf]) { result in
            if case .success(let url) = result, isUnlocked() { Task { if isUnlocked() { await scan.load(url) } } }
        }
        .fileExporter(isPresented: $exporting, document: exportFile, contentType: .plainText, defaultFilename: "compass-pdf-extract.txt") { _ in exportFile = nil }
        .onDisappear { scan.clear(); exportFile = nil; importing = false; exporting = false }
    }
}
