import SwiftUI
import PDFKit

struct PDFTextEditor: View {
    let page: PDFPage
    let apply: (PDFPage) -> Bool
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var needle = ""
    @State private var replacement = ""
    @AppStorage("saved.PDFTextEditor.size") private var size = 12.0
    @State private var message = ""
    @State private var previous: String?
    @State private var proposed: PDFPage?
    @FocusState private var typing: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                Label("Text-only page · \(text.count) characters",systemImage:"doc.text").font(.headline)
                VStack(alignment:.leading,spacing:12) {
                    Text("Check the extracted text and reading order. This replaces the layout, images, links and annotations on this page of the copy. Do not use for secure redaction.").font(.footnote)
                    TextEditor(text:$text).font(.system(size:CGFloat(max(12,size)))).focused($typing).frame(minHeight:280)
                        .scrollContentBackground(.hidden).padding(12).background(Color(uiColor:.systemBackground),in:RoundedRectangle(cornerRadius:10)).accessibilityLabel("Page contents")
                    Stepper("Font size \(Int(size)) pt", value:$size, in:6...36)
                }.id("Rebuild as a text page")
                VStack(alignment:.leading,spacing:10) {
                    Label("Find and replace",systemImage:"magnifyingglass").font(.headline)
                    TextField("Find exact text",text:$needle).guideField("Find exact text",empty:needle.isEmpty).focused($typing)
                    TextField("Replace with",text:$replacement).guideField("Replace with",empty:replacement.isEmpty).focused($typing)
                    Button("Replace all") {
                        let parts = text.components(separatedBy:needle)
                        guard parts.count > 1 else { message = "No matches."; return }
                        guard text.utf8.count + (parts.count-1) * replacement.utf8.count <= 120_000 else {
                            message = "Replacement is too long."; return
                        }
                        previous = text
                        text = parts.joined(separator:replacement)
                        message = "\(parts.count - 1) replacements."
                    }.disabled(needle.isEmpty || text.utf8.count > 120_000 || replacement.utf8.count > 120_000)
                    if let previous {
                        Button("Undo replacement") { text = previous; self.previous = nil; message = "" }
                    }
                }.padding().compassCard().id("Find and replace on this page")
                if !message.isEmpty { Text(message) }
                Button("Review replacement") { render() }.compassAction()
            }.padding()
            }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
            .modifier(WorkspaceJourney(key:"PDFTextEditor",stops:["Rebuild as a text page","Find and replace on this page"]))
            .pageIdentity("PDFTextEditor").navigationTitle("Edit page text")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement:.keyboard) { Button("Done") { typing = false } }
            }
            .onAppear { if text.isEmpty { text = page.string ?? "" } }
            .orbitSheet(isPresented: Binding(get:{ proposed != nil },set:{ if !$0 { proposed = nil } })) {
                if let target = proposed {
                    VStack {
                        Text("Text-only replacement").font(.headline).fridayLens()
                        Image(uiImage:target.thumbnail(of:CGSize(width:900,height:1300),for:.mediaBox))
                            .resizable().scaledToFit().accessibilityLabel("Preview of rebuilt page")
                        Button("Replace original page in copy",role:.destructive) {
                            if apply(target) { proposed = nil; dismiss() }
                            else { proposed = nil; message = "Page changed. Reopen the editor." }
                        }
                        Button("Keep editing") { proposed = nil }
                    }.padding()
                }
            }
        }
    }

    private func render() {
        typing = false
        let original = page.bounds(for:.cropBox).size
        let sideways = page.rotation % 180 != 0
        let rect = CGRect(x:0,y:0,width:sideways ? original.height : original.width,
                          height:sideways ? original.width : original.height)
        guard (90...2400).contains(rect.width), (90...2400).contains(rect.height),
              text.utf8.count <= 120_000, !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {
            message = "Enter text on a standard size page, up to 120 KB."; return
        }
        let area = rect.insetBy(dx:24,dy:24)
        let style = NSMutableParagraphStyle()
        style.lineBreakMode = .byCharWrapping
        let content = NSAttributedString(string:text, attributes:[
            .font:UIFont.systemFont(ofSize:CGFloat(size)), .foregroundColor:UIColor.black, .paragraphStyle:style
        ])
        let options: NSStringDrawingOptions = [.usesLineFragmentOrigin,.usesFontLeading]
        let bounds = content.boundingRect(with:CGSize(width:area.width,height:.greatestFiniteMagnitude),options:options,context:nil)
        guard ceil(bounds.height) <= area.height, bounds.width <= area.width + 0.5 else {
            message = "Text exceeds one page. Reduce the font or shorten the text."; return
        }
        let data = UIGraphicsPDFRenderer(bounds:rect).pdfData { context in
            context.beginPage()
            content.draw(with:area,options:options,context:nil)
        }
        guard let doc = PDFDocument(data:data), let result = doc.page(at:0),
              let rendered = result.string, rendered.filter({ !$0.isWhitespace }) == text.filter({ !$0.isWhitespace }) else {
            message = "Could not verify all characters. The original is unchanged."; return
        }
        doc.removePage(at:0)
        proposed = result
    }
}
