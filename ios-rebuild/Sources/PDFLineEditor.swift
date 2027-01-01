import SwiftUI
import PDFKit

import CoreText

/// Rebuild the crop box from a bitmap plus replacement glyphs and an optional
/// searchable text layer. Annotations are copied separately from the page image.
struct PDFLineEdit: Identifiable {
    let id = UUID()
    let page: PDFPage
    let text: String
    let areas: [CGRect]
    let box: CGRect
    let range: NSRange?
    let family: String?
    let initialBold: Bool

    init?(_ selection: PDFSelection?, page: PDFPage) {
        guard let selection, selection.pages.count == 1, selection.pages.first === page,
              let source = selection.string, !source.isEmpty, source.utf16.count <= 2500,
              page.rotation == 0, page.pageRef != nil else { return nil }
        let box = page.bounds(for:.cropBox)
        let lines = selection.selectionsByLine()
        guard (40...2000).contains(box.width), (40...2000).contains(box.height),
              (1...20).contains(lines.count) else { return nil }
        var areas = [CGRect](), labels = [String]()
        for line in lines {
            let mark = line.bounds(for:page).intersection(box)
            guard mark.width >= 2, mark.height >= 3, mark.height <= 200,
                  let value = line.string?.trimmingCharacters(in:.newlines), !value.isEmpty else { return nil }
            areas.append(CGRect(x:mark.minX-box.minX,y:box.maxY-mark.maxY,width:mark.width,height:mark.height))
            labels.append(value)
        }
        self.page = page
        self.box = box
        self.areas = areas
        text = labels.joined(separator:"\n")
        var font:UIFont?
        if let attributed = selection.attributedString, attributed.length > 0 {
            font = attributed.attribute(.font,at:0,effectiveRange:nil) as? UIFont
        }
        family = font?.fontName
        initialBold = font?.fontDescriptor.symbolicTraits.contains(.traitBold) ?? false
        // Only build the search layer when a contiguous range matches this exact selection.
        var match:NSRange?
        if let contents = page.string as NSString?, contents.length <= 80_000,
           contents.length == page.numberOfCharacters {
            var start = 0
            for _ in 0..<500 {
                let candidate = contents.range(of:source,options:.literal,range:NSRange(location:start,length:contents.length-start))
                guard candidate.location != NSNotFound else { break }
                if let slice = page.selection(for:candidate) {
                    let a = slice.bounds(for:page), b = selection.bounds(for:page)
                    if abs(a.minX-b.minX)<1 && abs(a.minY-b.minY)<1 && abs(a.maxX-b.maxX)<1 && abs(a.maxY-b.maxY)<1 {
                        match = candidate
                        break
                    }
                }
                start = NSMaxRange(candidate)
            }
        }
        range = match
    }

    private func fragments(_ range:NSRange) -> [(String,CGRect)]? {
        if range.length == 0 { return [] }
        guard let selection = page.selection(for:range), let original = page.string else { return nil }
        var pieces = [(String,CGRect)]()
        for line in selection.selectionsByLine() {
            guard let text = line.string?.trimmingCharacters(in:.newlines), !text.isEmpty else { continue }
            let bounds = line.bounds(for:page)
            guard !bounds.isEmpty, bounds.intersects(box), pieces.count < 1500 else { return nil }
            pieces.append((text,bounds.offsetBy(dx:-box.minX,dy:-box.minY)))
        }
        let expected = (original as NSString).substring(with:range)
        guard pieces.map({ $0.0 }).joined().filter({ !$0.isWhitespace }) == expected.filter({ !$0.isWhitespace }) else { return nil }
        return pieces
    }

    private func drawSearch(_ fragments:[(String,CGRect)],in cg:CGContext) {
        cg.saveGState()
        cg.translateBy(x:0,y:box.height)
        cg.scaleBy(x:1,y:-1)
        for (text,rect) in fragments {
            let font = UIFont.systemFont(ofSize:max(1,rect.height*0.82))
            let line = CTLineCreateWithAttributedString(NSAttributedString(string:text,attributes:[.font:font]))
            let width = CGFloat(CTLineGetTypographicBounds(line,nil,nil,nil))
            guard width > 0 else { continue }
            cg.textMatrix = CGAffineTransform(scaleX:rect.width/width,y:1)
            cg.textPosition = CGPoint(x:rect.minX,y:rect.minY-font.descender)
            cg.setTextDrawingMode(.invisible)
            CTLineDraw(line,cg)
        }
        cg.restoreGState()
        cg.textMatrix = .identity
    }

    func build(_ replacement:String,bold:Bool,background:UIColor,ink:UIColor,searchable:Bool,align:NSTextAlignment,matchFont:Bool) -> PDFPage? {
        let lines = replacement.components(separatedBy:"\n")
        guard let ref = page.pageRef, lines.count == areas.count, replacement.count <= 2500,
              lines.allSatisfy({ !$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }) else { return nil }
        var before = [(String,CGRect)](), after = [(String,CGRect)]()
        if searchable {
            guard let range, let first = fragments(NSRange(location:0,length:range.location)),
                  let last = fragments(NSRange(location:NSMaxRange(range),length:page.numberOfCharacters-NSMaxRange(range))) else { return nil }
            before = first; after = last
        }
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
            for area in areas { ctx.fill(area) }
        }
        var rendered = [(NSAttributedString,CGPoint)]()
        for (area,line) in zip(areas,lines) {
            let inherited = family.flatMap { UIFont(name:$0,size:area.height) }
            let fallback = UIFont.systemFont(ofSize:area.height,weight:bold ? .bold : .regular)
            let font = matchFont && bold == initialBold ? (inherited ?? fallback) : fallback
            let measured = (line as NSString).size(withAttributes:[.font:font])
            let size = area.height * min(area.width/max(1,measured.width),area.height/max(1,measured.height))
            guard size >= 4 else { return nil }
            let attributed = NSAttributedString(string:line,attributes:[.font:font.withSize(size),.foregroundColor:ink])
            let extent = attributed.size()
            guard extent.width <= area.width + 1 && extent.height <= area.height + 1 else { return nil }
            let x = align == .center ? area.midX-extent.width/2 : align == .right ? area.maxX-extent.width : area.minX
            rendered.append((attributed,CGPoint(x:x,y:area.midY-extent.height/2)))
        }
        let data = UIGraphicsPDFRenderer(bounds:bounds).pdfData { renderer in
            renderer.beginPage()
            bitmap.draw(in:bounds)
            drawSearch(before,in:renderer.cgContext)
            for (value,point) in rendered { value.draw(at:point) }
            drawSearch(after,in:renderer.cgContext)
        }
        let expectedText = before.map({$0.0}).joined() + replacement + after.map({$0.0}).joined()
        guard let doc = PDFDocument(data:data), let result = doc.page(at:0),
              result.string?.filter({ !$0.isWhitespace }) == expectedText.filter({ !$0.isWhitespace }) else { return nil }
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
    @State private var searchable = true
    @State private var matchFont = true
    @State private var align = NSTextAlignment.left
    @State private var ink = Color.black
    @State private var paperColor = Color.white
    @State private var candidate: PDFPage?
    @State private var error = ""
    @FocusState private var typing: Bool

    private var textInput:some View {
        VStack(alignment:.leading,spacing:12) {
            Label("Original selection",systemImage:"text.alignleft").font(.headline)
            Text(edit.text).font(.footnote).textSelection(.enabled).padding().compassCard()
            Text("Keep \(edit.areas.count) line(s). Each line fits its original position.").font(.caption)
            TextEditor(text:$replacement)
                .foregroundColor(ink)
                .scrollContentBackground(.hidden)
                .background { paperColor }
                .frame(minHeight:100).focused($typing).accessibilityLabel("Replacement text")
        }
    }

    private var formatting:some View {
        VStack(alignment:.leading,spacing:12) {
            Picker("Alignment",selection:$align) {
                Text("Left").tag(NSTextAlignment.left)
                Text("Center").tag(NSTextAlignment.center)
                Text("Right").tag(NSTextAlignment.right)
            }.pickerStyle(.segmented)
            Toggle("Match available source font",isOn:$matchFont)
            Toggle("Rebuild searchable text layer",isOn:$searchable).disabled(edit.range == nil)
            Toggle("Bold",isOn:$bold)
            ColorPicker("Text",selection:$ink,supportsOpacity:false)
            ColorPicker("Background",selection:$paperColor,supportsOpacity:false)
        }
    }

    private func buildPreview() {
        typing = false
        candidate = edit.build(replacement,bold:bold,background:UIColor(paperColor),
                               ink:UIColor(ink),searchable:searchable,align:align,matchFont:matchFont)
        error = candidate == nil ? "Check line count and length. If reading order or font verification fails, try the system font or disable search reconstruction." : ""
    }

    private func review(_ page:PDFPage) -> some View {
        VStack(alignment:.leading,spacing:12) {
            Label("Review the edited page",systemImage:"doc.text.magnifyingglass").font(.headline)
            ScrollView([.horizontal,.vertical]) {
                Image(uiImage:page.thumbnail(of:CGSize(width:1400,height:1800),for:.mediaBox))
                    .resizable().scaledToFit().frame(width:660)
                    .accessibilityLabel("Edited page showing " + replacement)
            }.frame(height:380)
            Button("Apply to copy") {
                if apply(page) { dismiss() }
                else { error = "The page changed. Select the text again." }
            }
        }
    }

    private var editor:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:16) {
                textInput
                formatting
                Text("Page artwork becomes an image. Search reconstruction requires an exact reading-order match. When disabled, only replacements remain searchable on this page. Check edges before applying. Never use this for redaction.").font(.footnote)
                Button("Preview in place",action:buildPreview)
                    .disabled(replacement.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                if !error.isEmpty { Text(error) }
                if let candidate { review(candidate) }
            }.padding()
        }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
    }

    var body: some View {
        NavigationStack {
            editor
            .pageIdentity("PDFLineEditor").navigationTitle("Replace in place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.keyboard) { Button("Done") { typing = false } }
            }
            .onAppear { replacement = edit.text; searchable = edit.range != nil; bold = edit.initialBold }
            .onChange(of:searchable) { _,_ in candidate = nil }
            .onChange(of:matchFont) { _,_ in candidate = nil }
            .onChange(of:align) { _,_ in candidate = nil }
            .onChange(of:replacement) { _,_ in candidate = nil }
            .onChange(of:bold) { _,_ in candidate = nil }
            .onChange(of:ink) { _,_ in candidate = nil }
            .onChange(of:paperColor) { _,_ in candidate = nil }
        }
    }
}
