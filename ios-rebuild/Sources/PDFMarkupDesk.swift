import SwiftUI
import PDFKit
import UniformTypeIdentifiers

private struct PDFSurface: UIViewRepresentable {
    let viewer: PDFView
    func makeUIView(context: Context) -> PDFView {
        viewer.autoScales = true
        viewer.displayMode = .singlePageContinuous
        return viewer
    }
    func updateUIView(_ view: PDFView, context: Context) {}
}

struct PDFMarkupDesk: View {
    @State private var viewer = PDFView()
    @State private var picking = false
    @State private var exporting = false
    @State private var output: MediaCopy?
    @State private var note = ""
    @State private var status = ""
    @State private var loaded = false
    @State private var busy = false
    @State private var edits: [[PDFAnnotation]] = []
    @State private var confirmReplace = false
    @State private var search = ""
    @State private var lastMatch: PDFSelection?
    @State private var page = ""

    var body: some View {
        VStack(spacing: 10) {
            HStack {
                Button("Open PDF") {
                    if edits.isEmpty && note.isEmpty { picking = true }
                    else { confirmReplace = true }
                }
                Spacer()
                Button("Undo", action: undo).disabled(edits.isEmpty)
                Button("Save copy", action: save).disabled(!loaded)
            }
            .disabled(busy)
            .padding(.horizontal)
            if busy { ProgressView("Reading PDF…") }
            if !status.isEmpty { Text(status).font(.caption).padding(.horizontal) }
            if loaded {
                PDFSurface(viewer: viewer)
                HStack {
                    TextField("Find text", text: $search)
                        .onChange(of: search) { _, _ in lastMatch = nil }
                        .onSubmit { find() }
                    Button("Next") { find() }
                    Menu("Markup") {
                        Button("Highlight") { highlight(.highlight) }
                        Button("Underline") { highlight(.underline) }
                        Button("Strike through") { highlight(.strikeOut) }
                    }
                }.padding(.horizontal)
                HStack {
                    Button("Previous page") { viewer.goToPreviousPage(nil) }
                    TextField("Page", text: $page).keyboardType(.numberPad).frame(maxWidth: 58)
                    Button("Go") {
                        guard let document = viewer.document, let number = Int(page),
                              number > 0, number <= document.pageCount, let target = document.page(at: number - 1) else {
                            status = "Enter a page from 1 to \(viewer.document?.pageCount ?? 0)."; return
                        }
                        viewer.go(to: target)
                        status = "Page \(number) of \(document.pageCount)"
                    }
                    Button("Next page") { viewer.goToNextPage(nil) }
                }.font(.caption)
                HStack {
                    TextField("Note on current page", text: $note)
                        .textFieldStyle(.roundedBorder)
                    Button("Add note", action: annotate)
                        .disabled(note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }.padding(.horizontal)
                Text("Notes are attached as PDF comments. Export before leaving. Copies may retain original metadata and invalidate digital signatures.")
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal)
            } else {
                ContentUnavailableView("Open a PDF from Files", systemImage: "doc.richtext", description: Text("Choose an unlocked PDF up to 25 MB and 250 pages that permits annotation."))
            }
        }
        .navigationTitle("PDF markup")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Replace this document and edits?", isPresented: $confirmReplace, titleVisibility: .visible) {
            Button("Choose another PDF", role: .destructive) { picking = true }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.pdf]) { result in
            Task { await open(result) }
        }
        .fileExporter(isPresented: $exporting, document: output, contentType: .pdf, defaultFilename: "Compass-annotated") { result in
            defer { output = nil }
            do { _ = try result.get(); status = "Annotated copy saved." }
            catch { status = error.localizedDescription }
        }
    }

    private func open(_ result: Result<URL, Error>) async {
        busy = true
        defer { busy = false }
        do {
            let url = try result.get()
            let data = try await Task.detached(priority: .userInitiated) {
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                guard try handle.seekToEnd() <= 25_000_000 else { throw CocoaError(.fileReadTooLarge) }
                try handle.seek(toOffset: 0)
                return try handle.readToEnd() ?? Data()
            }.value
            guard let document = PDFDocument(data: data), !document.isLocked,
                  (1...250).contains(document.pageCount), document.allowsCommenting else {
                status = "Use an unlocked PDF with annotation permission and 1–250 pages."
                return
            }
            page = ""
            search = ""
            lastMatch = nil
            viewer.document = document
            viewer.autoScales = true
            edits = []
            note = ""
            loaded = true
            status = "Long-press text to select it, or add a note."
        } catch { status = error.localizedDescription }
    }

    private func find() {
        let text = search.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let doc = viewer.document, !text.isEmpty else { status = "Enter search text."; return }
        let hit = doc.findString(text, fromSelection: lastMatch, withOptions: .caseInsensitive)
        let wrapped = hit == nil && lastMatch != nil
        guard let selection = hit ?? (wrapped ? doc.findString(text, fromSelection: nil, withOptions: .caseInsensitive) : nil) else {
            status = "No selectable text matched."
            viewer.clearSelection()
            return
        }
        lastMatch = selection
        viewer.setCurrentSelection(selection, animate: false)
        viewer.go(to: selection)
        status = wrapped ? "Search restarted from page one." : "Match selected."
    }

    private func highlight(_ kind: PDFAnnotationSubtype) {
        guard let selection = viewer.currentSelection else {
            status = "Select text first. Scanned images may have no text."
            return
        }
        var additions: [PDFAnnotation] = []
        for line in selection.selectionsByLine() {
            for page in line.pages {
                let bounds = line.bounds(for: page)
                guard !bounds.isEmpty else { continue }
                let mark = PDFAnnotation(bounds: bounds, forType: kind, withProperties: nil)
                mark.color = kind == .highlight ? .systemYellow : .systemRed
                page.addAnnotation(mark)
                additions.append(mark)
            }
        }
        guard !additions.isEmpty else { status = "No selectable text found."; return }
        edits.append(additions)
        viewer.clearSelection()
        status = "Markup added."
    }

    private func annotate() {
        guard let page = viewer.currentPage else { status = "Scroll to a page first."; return }
        let visible = viewer.convert(viewer.bounds, to: page).intersection(page.bounds(for: .cropBox))
        guard !visible.isEmpty else { status = "Scroll to a visible page first."; return }
        let side = min(26, visible.width, visible.height)
        let offset = CGFloat(edits.count % 6) * (visible.width - side) / 6
        let bounds = CGRect(x: visible.minX + offset, y: visible.midY - side / 2, width: side, height: side)
        let mark = PDFAnnotation(bounds: bounds, forType: .text, withProperties: nil)
        mark.contents = note
        mark.color = .systemYellow
        page.addAnnotation(mark)
        edits.append([mark])
        note = ""
        status = "Comment added."
    }

    private func undo() {
        guard let group = edits.popLast() else { return }
        for mark in group { mark.page?.removeAnnotation(mark) }
        status = "Last markup removed."
    }

    private func save() {
        guard note.isEmpty else { status = "Add or clear the pending note before export."; return }
        guard let original = viewer.document, let data = original.dataRepresentation(),
              let copy = PDFDocument(data: data), copy.pageCount == original.pageCount else {
            status = "Could not verify the PDF copy."
            return
        }
        for index in 0..<original.pageCount {
            guard let sourcePage = original.page(at: index), let outputPage = copy.page(at: index),
                  sourcePage.annotations.count == outputPage.annotations.count else {
                status = "Page or annotation count changed during export."
                return
            }
        }
        output = MediaCopy(data)
        exporting = true
    }
}
