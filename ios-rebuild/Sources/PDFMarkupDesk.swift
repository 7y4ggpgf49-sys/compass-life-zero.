import SwiftUI
import UIKit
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
    private enum Edit {
        case markup([PDFAnnotation])
        case rotation(PDFPage, Int)
        case moved(PDFPage, Int)
        case removed(PDFPage, Int)
        case rewritten(PDFPage, PDFPage)
        case changedText(PDFAnnotation, String?)
    }
    @State private var edits: [Edit] = []
    @State private var removeIndex: Int?
    @State private var lineEdit: PDFLineEdit?
    @State private var editingPage: PDFPage?
    @State private var choosingAnnotation = false
    @State private var placing = false
    @State private var fontSize: CGFloat = 16
    private enum Field: Hashable { case search, page, note }
    @FocusState private var typing: Field?
    @State private var confirmReplace = false
    @State private var originalBytes:Data?
    @State private var confirmCover = false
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
                    .simultaneousGesture(SpatialTapGesture().onEnded { tap in
                        if placing { placeText(tap.location) }
                    })
                    .accessibilityAction(named: "Place text in center") {
                        placeText(CGPoint(x: viewer.bounds.width / 2, y: viewer.bounds.height / 2))
                    }
                    .disabled(busy)
                HStack {
                    TextField("Find text", text: $search).guideField("Find text",empty:search.isEmpty).focused($typing, equals: .search)
                        .onChange(of: search) { _, _ in lastMatch = nil }
                        .onSubmit { find() }
                    Button("Next") { find() }
                    Menu("Markup") {
                        Button("Replace selection in place") {
                            guard let (doc,current,_) = editablePage(), canRewrite(doc,current),
                                  let edit = PDFLineEdit(viewer.currentSelection,page:current) else {
                                status = "Select up to 20 lines on an unrotated, unrestricted text page without form fields."; return
                            }
                            lineEdit = edit
                        }
                        Button("Cover selection with typed text") { confirmCover = true }
                        Button("Rewrite page text") { beginRewrite() }
                        Button("Update existing annotation") { choosingAnnotation = true }
                        Button("Highlight") { highlight(.highlight) }
                        Button("Underline") { highlight(.underline) }
                        Button("Strike through") { highlight(.strikeOut) }
                    }
                }.padding(.horizontal)
                HStack {
                    Button("Previous page") { viewer.goToPreviousPage(nil) }
                    TextField("Page", text: $page).guideField("Page",empty:page.isEmpty).focused($typing, equals: .page).keyboardType(.numberPad).frame(maxWidth: 58)
                    Button("Go") {
                        typing = nil
                        guard let document = viewer.document, let number = Int(page),
                              number > 0, number <= document.pageCount, let target = document.page(at: number - 1) else {
                            status = "Enter a page from 1 to \(viewer.document?.pageCount ?? 0)."; return
                        }
                        viewer.go(to: target)
                        status = "Page \(number) of \(document.pageCount)"
                    }
                    Button("Next page") { viewer.goToNextPage(nil) }
                    pageMenu
                }.font(.caption).padding(.horizontal)
                HStack {
                    TextField("Comment or text", text: $note).guideField("Comment or text",empty:note.isEmpty).focused($typing, equals: .note)
                        .textFieldStyle(.roundedBorder)
                    Button("Comment", action: annotate)
                        .disabled(note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Menu(placing ? "Placing…" : "Text") {
                        Picker("Size", selection: $fontSize) {
                            ForEach([12, 16, 20, 24, 32], id: \.self) { size in
                                Text("\(size) pt").tag(CGFloat(size))
                            }
                        }
                        Button("Tap to place") {
                            typing = nil
                            placing = true
                            status = "Tap the page to center this text there."
                        }.disabled(note.isEmpty)
                        Button("Center on visible page") {
                            typing = nil
                            placeText(CGPoint(x: viewer.bounds.width / 2, y: viewer.bounds.height / 2))
                        }.disabled(note.isEmpty)
                        if placing { Button("Cancel placement") { placing = false; status = "" } }
                    }
                }.padding(.horizontal)
                Text("Text overlays leave the original content visible and searchable. They cannot redact information. Export before leaving. Copies may retain original metadata and invalidate digital signatures.")
                    .font(.caption).foregroundStyle(.secondary).padding(.horizontal)
            } else {
                ContentUnavailableView("Open a PDF from Files", systemImage: "doc.richtext", description: Text("Choose an unlocked PDF up to 25 MB and 250 pages that permits annotation."))
            }
        }
        .disabled(busy)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Done") { typing = nil }
            }
        }
        .confirmationDialog("Cover the selection with the text in the comment field? This keeps the original text searchable underneath the annotation. Never use it for redaction.",isPresented:$confirmCover,titleVisibility:.visible) {
            Button("Apply visible overlay") { coverSelection() }
        }
        .pageIdentity("PDFMarkupDesk").navigationTitle("PDF markup")
        .orbitSheet(isPresented:Binding(get:{ editingPage != nil },set:{ if !$0 { editingPage = nil } })) {
            if let original = editingPage {
                PDFTextEditor(page:original) { replace(original,with:$0) }
            }
        }
        .orbitSheet(item:$lineEdit) { edit in
            PDFLineEditor(edit:edit) { replace(edit.page,with:$0) }
        }
        .confirmationDialog("Choose text or comment to replace with the comment field",isPresented:$choosingAnnotation,titleVisibility:.visible) {
            ForEach(viewer.currentPage?.annotations ?? [],id:\.self) { mark in
                if [PDFAnnotationSubtype.text.rawValue,PDFAnnotationSubtype.freeText.rawValue].contains(mark.type ?? "") {
                    Button(String((mark.contents ?? "Untitled").prefix(60))) { updateAnnotation(mark) }
                }
            }
            Button("Cancel",role:.cancel) {}
        }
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
            originalBytes = data
            viewer.document = document
            viewer.autoScales = true
            edits = []
            removeIndex = nil
            placing = false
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
        guard viewer.document?.allowsCommenting == true, let selection = viewer.currentSelection else {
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
        edits.append(.markup(additions))
        viewer.clearSelection()
        status = "Markup added."
    }

    private func coverSelection() {
        let text = note.trimmingCharacters(in:.whitespacesAndNewlines)
        guard let selected = viewer.currentSelection, selected.pages.count == 1, let target = selected.pages.first,
              target.rotation == 0, viewer.document?.allowsCommenting == true,
              selected.selectionsByLine().count == 1, !text.isEmpty, text.count <= 300,
              !text.contains(where:\.isNewline) else {
            status = "Enter short text in the comment field and select one line on an unrotated page."; return
        }
        let rect = selected.bounds(for:target).intersection(target.bounds(for:.cropBox))
        guard rect.width > 10, rect.height > 6 else { status = "Choose a larger text selection."; return }
        let sample = (text as NSString).size(withAttributes:[.font:UIFont.systemFont(ofSize:12)])
        let size = min(12*(rect.width-5)/max(1,sample.width),12*(rect.height-2)/max(1,sample.height))
        guard size >= 4 else { status = "Shorten the text to fit this selection."; return }
        let mark = PDFAnnotation(bounds:rect,forType:.freeText,withProperties:nil)
        let border = PDFBorder(); border.lineWidth = 0
        mark.border = border
        mark.font = .systemFont(ofSize:size)
        mark.fontColor = .black
        mark.color = .white
        mark.contents = text
        mark.shouldPrint = true
        target.addAnnotation(mark)
        edits.append(.markup([mark]))
        viewer.clearSelection()
        note = ""; placing = false; typing = nil
        status = "Added a removable text overlay. The original page text is still searchable."
    }

    private func annotate() {
        guard viewer.document?.allowsCommenting == true, let page = viewer.currentPage else { status = "Scroll to a page first."; return }
        let visible = viewer.convert(viewer.bounds, to: page).intersection(page.bounds(for: .cropBox))
        guard !visible.isEmpty else { status = "Scroll to a visible page first."; return }
        let side = min(26, visible.width, visible.height)
        let offset = CGFloat(edits.count % 6) * (visible.width - side) / 6
        let bounds = CGRect(x: visible.minX + offset, y: visible.midY - side / 2, width: side, height: side)
        let mark = PDFAnnotation(bounds: bounds, forType: .text, withProperties: nil)
        mark.contents = note
        mark.color = .systemYellow
        page.addAnnotation(mark)
        edits.append(.markup([mark]))
        typing = nil; placing = false
        note = ""
        status = "Comment added."
    }

    private var pageMenu: some View {
        Menu("Pages") {
            Button("Rotate left") { rotate(-90) }
            Button("Rotate right") { rotate(90) }
            Button("Move one page earlier") { move(offset: -1) }
            Button("Move one page later") { move(offset: 1) }
            Button("Move to page number entered") { move(offset: nil) }
            Button("Remove current page", role: .destructive) {
                guard let (doc, _, index) = editablePage(), doc.pageCount > 1 else { return }
                removeIndex = index
            }.disabled((viewer.document?.pageCount ?? 0) <= 1)
        }
        .confirmationDialog("Remove page \((removeIndex ?? 0) + 1) from this copy?",
                            isPresented: Binding(get: { removeIndex != nil }, set: { if !$0 { removeIndex = nil } }),
                            titleVisibility: .visible) {
            if let index = removeIndex {
                Button("Remove page", role: .destructive) { remove(at: index) }
            }
        }
    }

    private func editablePage() -> (PDFDocument, PDFPage, Int)? {
        typing = nil
        guard let doc = viewer.document, doc.allowsDocumentAssembly, doc.allowsDocumentChanges else {
            status = "This PDF does not allow page changes and assembly."
            return nil
        }
        guard let current = viewer.currentPage, doc.index(for: current) < doc.pageCount else {
            status = "Scroll to a page first."
            return nil
        }
        return (doc, current, doc.index(for: current))
    }

    private func preparePageEdit() {
        viewer.clearSelection()
        lastMatch = nil
        placing = false
        typing = nil
    }

    private func refresh(_ doc: PDFDocument, at target: PDFPage, message: String) {
        viewer.document = nil
        viewer.document = doc
        viewer.autoScales = true
        viewer.go(to: target)
        page = String(doc.index(for: target) + 1)
        status = "\(message) Page \(page) of \(doc.pageCount)."
    }

    private func rotate(_ delta: Int) {
        guard let (doc, current, _) = editablePage() else { return }
        preparePageEdit()
        edits.append(.rotation(current, current.rotation))
        current.rotation = (current.rotation + delta + 360) % 360
        refresh(doc, at: current, message: "Rotated.")
    }

    private func move(offset: Int?) {
        guard let (doc, current, index) = editablePage() else { return }
        guard let number = offset.map({ index + 1 + $0 }) ?? Int(page),
              (1...doc.pageCount).contains(number), number != index + 1 else {
            status = "Choose a different position from 1 to \(doc.pageCount)."
            return
        }
        preparePageEdit()
        edits.append(.moved(current, index))
        doc.removePage(at: index)
        doc.insert(current, at: number - 1)
        refresh(doc, at: current, message: "Moved.")
    }

    private func remove(at index: Int) {
        guard let (doc, current, active) = editablePage(), index == active, doc.pageCount > 1,
              let next = doc.page(at: index + 1 < doc.pageCount ? index + 1 : index - 1) else { return }
        preparePageEdit()
        edits.append(.removed(current, index))
        doc.removePage(at: index)
        refresh(doc, at: next, message: "Removed page \(index + 1).")
    }

    private func placeText(_ point: CGPoint) {
        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, text.count <= 1000 else {
            status = "Enter 1–1,000 characters for the overlay."
            return
        }
        let location = CGPoint(x: point.x + viewer.bounds.minX, y: point.y + viewer.bounds.minY)
        guard viewer.document?.allowsCommenting == true,
              let target = viewer.page(for: location, nearest: false) else {
            status = "Choose a point inside a page."
            return
        }
        let center = viewer.convert(location, to: target)
        let area = target.bounds(for: .cropBox).insetBy(dx: 4, dy: 4)
        let font = UIFont.systemFont(ofSize: fontSize)
        let width = min(320, area.width)
        guard width > 32 else { status = "Page too narrow for text."; return }
        let measured = (text as NSString).boundingRect(
            with: CGSize(width: width - 16, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading], attributes: [.font: font], context: nil)
        let height = ceil(measured.height) + 14
        guard height <= area.height else { status = "Use shorter text or a smaller size."; return }
        let box = CGRect(x: max(area.minX, min(center.x - width / 2, area.maxX - width)),
                         y: max(area.minY, min(center.y - height / 2, area.maxY - height)),
                         width: width, height: height)
        let label = PDFAnnotation(bounds: box, forType: .freeText, withProperties: nil)
        label.font = font
        label.fontColor = .black
        label.alignment = .center
        label.color = .clear
        label.contents = text
        label.shouldPrint = true
        target.addAnnotation(label)
        edits.append(.markup([label]))
        note = ""
        typing = nil
        placing = false
        status = "Text added. Undo to place it again."
    }

    private func replace(_ original:PDFPage,with updated:PDFPage) -> Bool {
        guard let doc = viewer.document, canRewrite(doc,original) else { return false }
        let index = doc.index(for:original)
        guard index < doc.pageCount else { return false }
        preparePageEdit()
        doc.removePage(at:index)
        doc.insert(updated,at:index)
        edits.append(.rewritten(original,updated))
        refresh(doc,at:updated,message:"Page replaced in copy.")
        return true
    }

    private func canRewrite(_ doc:PDFDocument, _ page:PDFPage) -> Bool {
        !doc.isEncrypted && doc.allowsCopying && doc.allowsDocumentAssembly &&
        doc.allowsDocumentChanges && doc.allowsPrinting && doc.allowsFormFieldEntry &&
        !page.annotations.contains(where:{ $0.type == PDFAnnotationSubtype.widget.rawValue })
    }

    private func beginRewrite() {
        guard let (doc,current,_) = editablePage() else { return }
        guard canRewrite(doc,current) else {
            status = "Choose a page without form fields in an unrestricted, unencrypted PDF."; return
        }
        guard let source = current.string, !source.isEmpty, source.utf8.count <= 120_000 else {
            status = "Choose a page with selectable text up to 120 KB."; return
        }
        editingPage = current
    }

    private func updateAnnotation(_ mark:PDFAnnotation) {
        guard viewer.document?.allowsCommenting == true, mark.page === viewer.currentPage else { return }
        guard !note.isEmpty, note.count <= 1000 else { status = "Enter new text in the comment field."; return }
        edits.append(.changedText(mark,mark.contents))
        mark.contents = note
        note = ""
        viewer.setNeedsDisplay()
        status = "Annotation updated."
    }

    private func undo() {
        guard let doc = viewer.document, let edit = edits.last else { return }
        preparePageEdit()
        switch edit {
        case .rewritten(let old,let new):
            let index = doc.index(for:new)
            guard index < doc.pageCount else { status = "Page unavailable."; return }
            doc.removePage(at:index)
            doc.insert(old,at:index)
            refresh(doc,at:old,message:"Original page restored.")
        case .changedText(let mark,let old):
            mark.contents = old
            viewer.setNeedsDisplay()
            status = "Annotation restored."
        case .markup(let marks):
            let target = marks.first?.page
            for mark in marks { mark.page?.removeAnnotation(mark) }
            if let target { viewer.go(to: target) }
            if note.isEmpty, marks.count == 1, marks.first?.type == PDFAnnotationSubtype.freeText.rawValue {
                note = marks.first?.contents ?? ""
            }
            status = "Last markup removed."
        case .rotation(let target, let angle):
            target.rotation = angle
            refresh(doc, at: target, message: "Rotation undone.")
        case .moved(let target, let index):
            let current = doc.index(for: target)
            guard current < doc.pageCount, index < doc.pageCount else { status = "Unable to restore page order."; return }
            doc.removePage(at: current)
            doc.insert(target, at: index)
            refresh(doc, at: target, message: "Move undone.")
        case .removed(let target, let index):
            doc.insert(target, at: index)
            refresh(doc, at: target, message: "Page restored.")
        }
        edits.removeLast()
    }

    private func save() {
        guard note.isEmpty else { status = "Add or clear the pending note before export."; return }
        if edits.isEmpty, let data = originalBytes, let doc = viewer.document,
           !(0..<doc.pageCount).contains(where:{ index in
               doc.page(at:index)?.annotations.contains(where:{ $0.type == PDFAnnotationSubtype.widget.rawValue }) == true
           }) {
            output = MediaCopy(data)
            exporting = true
            return
        }
        guard let original = viewer.document, !original.isLocked, original.allowsCommenting,
              let data = original.dataRepresentation(), !data.isEmpty,
              let copy = PDFDocument(data: data), !copy.isLocked, copy.pageCount == original.pageCount,
              !original.isEncrypted || copy.isEncrypted,
              original.allowsCopying || !copy.allowsCopying,
              original.allowsPrinting || !copy.allowsPrinting,
              original.allowsDocumentAssembly || !copy.allowsDocumentAssembly,
              original.allowsDocumentChanges || !copy.allowsDocumentChanges,
              original.allowsFormFieldEntry || !copy.allowsFormFieldEntry else {
            status = "Could not verify the PDF copy."
            return
        }
        for index in 0..<original.pageCount {
            guard let sourcePage = original.page(at: index), let outputPage = copy.page(at: index),
                  sourcePage.string == outputPage.string,
                  (sourcePage.rotation + 360) % 360 == (outputPage.rotation + 360) % 360,
                  sourcePage.annotations.count == outputPage.annotations.count,
                  sourcePage.annotations.compactMap({ $0.type }).sorted() == outputPage.annotations.compactMap({ $0.type }).sorted(),
                  sourcePage.annotations.compactMap({ $0.contents }).sorted() == outputPage.annotations.compactMap({ $0.contents }).sorted() else {
                status = "Page rotation or annotation data changed during export."
                return
            }
        }
        output = MediaCopy(data)
        exporting = true
    }
}
