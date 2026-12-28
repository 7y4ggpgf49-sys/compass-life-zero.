import SwiftUI
import PDFKit

/// Replaces one selected line on a flattened copy of a page. A bitmap keeps
/// discarded glyphs out of the new page's text stream. This is not redaction.
struct PDFLineEdit: Identifiable {
    let id = UUID()
    let page: PDFPage
    let text: String
    let area: CGRect
    let box: CGRect

    init?(_ selection: PDFSelection?, page: PDFPage) {
        guard let selection, selection.pages.count == 1, selection.pages.first === page,
              let text = selection.string, !text.isEmpty, text.count <= 300,
              selection.selectionsByLine().count == 1, page.rotation == 0,
              page.pageRef != nil else { return nil }
        let box = page.bounds(for:.cropBox)
        let mark = selection.bounds(for:page).intersection(box)
        guard (40...2000).contains(box.width), (40...2000).contains(box.height),
              mark.width >= 2, mark.height >= 3, mark.height <= 200 else { return nil }
        self.page = page
        self.text = text
        self.box = box
        self.area = CGRect(x: mark.minX-box.minX, y:box.maxY-mark.maxY,width:mark.width,height:mark.height)
    }

    func build(_ replacement:String, bold:Bool, background:UIColor, ink:UIColor) -> PDFPage? {
        guard let ref = page.pageRef, !replacement.isEmpty, replacement.count <= 300,
              !replacement.contains(where:\.isNewline) else { return nil }
        let bounds = CGRect(origin:.zero,size:box.size)
        let format = UIGraphicsImageRendererFormat()
        format.scale = min(3,3200/max(box.width,box.height))
        format.opaque = true
        let bitmap = UIGraphicsImageRenderer(bounds:bounds,format:format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(bounds)
            let cg = ctx.cgContext
            cg.saveGState()
            cg.translateBy(x:0,y:box.height)
            cg.scaleBy(x:1,y:-1)
            cg.translateBy(x:-box.minX,y:-box.minY)
            cg.drawPDFPage(ref)
            cg.restoreGState()
            background.setFill()
            ctx.fill(area)
        }
        let font = UIFont.systemFont(ofSize:area.height,weight:bold ? .bold : .regular)
        let measured = (replacement as NSString).size(withAttributes:[.font:font])
        let size = area.height * min(area.width/max(1,measured.width),area.height/max(1,measured.height))
        guard size >= 4 else { return nil }
        let attributes: [NSAttributedString.Key:Any] = [.font:font.withSize(size),.foregroundColor:ink]
        let height = (replacement as NSString).size(withAttributes:attributes).height
        let data = UIGraphicsPDFRenderer(bounds:bounds).pdfData { renderer in
            renderer.beginPage()
            bitmap.draw(in:bounds)
            (replacement as NSString).draw(at:CGPoint(x:area.minX,y:area.midY-height/2),withAttributes:attributes)
        }
        guard let doc = PDFDocument(data:data), let result = doc.page(at:0),
              result.string?.filter({ !$0.isWhitespace }) == replacement.filter({ !$0.isWhitespace }) else { return nil }
        doc.removePage(at:0)
        for original in page.annotations {
            guard let mark = original.copy() as? PDFAnnotation, mark !== original else { return nil }
            mark.bounds = original.bounds.offsetBy(dx:-box.minX,dy:-box.minY)
            result.addAnnotation(mark)
        }
        return result
    }
}

struct PDFLineEditor: View {
    let edit: PDFLineEdit
    let apply: (PDFPage) -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var replacement = ""
    @State private var bold = false
    @State private var ink = Color.black
    @State private var background = Color.white
    @State private var candidate: PDFPage?
    @State private var error = ""
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("Replace selected text") {
                    Text(edit.text).font(.footnote)
                    TextField("New text",text:$replacement).focused($typing)
                    Toggle("Bold",isOn:$bold)
                    ColorPicker("Text",selection:$ink,supportsOpacity:false)
                    ColorPicker("Background",selection:$background,supportsOpacity:false)
                    Text("Keeps the visible layout and images. The rest of this page becomes an image and loses text search. Check the background and edges in preview. Do not use for redaction.").font(.footnote)
                    Button("Preview in place") {
                        typing = false
                        candidate = edit.build(replacement,bold:bold,background:UIColor(background),ink:UIColor(ink))
                        error = candidate == nil ? "Use shorter text or a wider selection. Some annotations and fonts cannot be copied." : ""
                    }.disabled(replacement.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    if !error.isEmpty { Text(error) }
                }
                if let candidate {
                    Section("Review the edited page") {
                        ScrollView([.horizontal,.vertical]) {
                            Image(uiImage:candidate.thumbnail(of:CGSize(width:1400,height:1800),for:.mediaBox))
                                .resizable().scaledToFit().frame(width:660)
                                .accessibilityLabel("Edited page showing " + replacement)
                        }.frame(height:380)
                        Button("Apply to copy") {
                            if apply(candidate) { dismiss() }
                            else { error = "The page changed. Select the text again." }
                        }
                    }
                }
            }
            .navigationTitle("Replace in place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.keyboard) { Button("Done") { typing = false } }
            }
            .onAppear { replacement = edit.text }
            .onChange(of:replacement) { _,_ in candidate = nil }
            .onChange(of:bold) { _,_ in candidate = nil }
            .onChange(of:ink) { _,_ in candidate = nil }
            .onChange(of:background) { _,_ in candidate = nil }
        }
    }
}
