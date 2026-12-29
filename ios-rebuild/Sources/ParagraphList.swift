import SwiftUI
import UIKit

struct ParagraphList: View {
    @Binding var paragraphs: [OfficeParagraph]
    @Binding var layout: WordLayout
    var body: some View {
        CompassList {
            WordTools(paragraphs:$paragraphs,layout:$layout)
            ForEach(paragraphs.indices,id:\.self) { index in
                let item = paragraphs[index]
                NavigationLink {
                    EditParagraph(draft:item) { updated in
                        guard paragraphs.indices.contains(index) else { return }
                        paragraphs[index] = updated
                    }
                } label: {
                    VStack(alignment:.leading) {
                        Text("Paragraph \(index+1) · \(item.alignment)").font(.caption)
                        if let image = item.image, let preview = WordTools.thumbnail(image.bytes,edge:280) {
                            Image(uiImage:UIImage(cgImage:preview)).resizable().scaledToFit().frame(maxHeight:100).accessibilityLabel(image.caption)
                        }
                        if let table = item.table { Text("Table • " + String(table.count) + " rows") }
                        if !item.text.isEmpty || item.image == nil { Text(verbatim:item.text.isEmpty ? "Blank" : item.text).lineLimit(3) }
                    }
                }
            }.onDelete { offsets in if offsets.count < paragraphs.count { paragraphs.remove(atOffsets:offsets) } }
            .onMove { indices,target in paragraphs.move(fromOffsets:indices,toOffset:target) }
            Button("Add paragraph") { paragraphs.append(OfficeParagraph(runs:[OfficeRun()])) }.disabled(paragraphs.count >= 5000)
        }
    }
}

private struct EditParagraph: View {
    @State var draft: OfficeParagraph
    let save: (OfficeParagraph) -> Void
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        CompassForm {
                if draft.table == nil {
                    Text(draft.text).frame(maxWidth:.infinity,alignment:draft.alignment == "right" ? .trailing : draft.alignment == "center" ? .center : .leading)
                        .multilineTextAlignment(draft.alignment == "right" ? .trailing : draft.alignment == "center" ? .center : .leading)
                        .padding(.bottom,CGFloat(max(0,draft.after ?? 0))/20).padding().compassCard()
                        .accessibilityLabel("Alignment preview " + draft.text)
                }
            if draft.table != nil { WordTableEditor(draft:$draft) }
            else {
            WordParagraphSettings(draft:$draft)
            Picker("Alignment",selection:$draft.alignment) {
                Text("Left").tag("left"); Text("Right").tag("right")
                Text("Center").tag("center"); Text("Justified").tag("both")
            }
            Stepper("Space after • \((draft.after ?? 0)/20) pt",value:Binding(get:{(draft.after ?? 0)/20},set:{draft.after = 20*$0}),in:0...1584)
            ForEach(draft.runs.indices,id:\.self) { i in
                Section("Text segment \(i+1)") { RunControls(run:$draft.runs[i]) }
            }.onDelete { offsets in if offsets.count < draft.runs.count { draft.runs.remove(atOffsets:offsets) } }
            Button("Add text segment") { draft.runs.append(OfficeRun()) }
            }
        }.pageIdentity("EditParagraph").navigationTitle(draft.table == nil ? "Format block" : "Edit table")
        .toolbar { Button("Save") { save(draft); dismiss() } }
    }
}

private struct RunControls: View {
    @Binding var run: OfficeRun
    var body: some View {
        TextField("Text",text:$run.text,axis:.vertical)
        TextField("Optional HTTPS hyperlink",text:$run.link)
            .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
        if !run.link.isEmpty && !OfficeRun.validLink(run.link) {
            Text("Use an HTTPS link without credentials before exporting.").foregroundStyle(.red)
        }
        Picker("Highlight",selection:$run.highlight) {
            Text("None").tag("")
            ForEach(OfficeRun.highlights,id:\.self) { Text($0.capitalized).tag($0) }
        }
        Picker("Baseline",selection:$run.baseline) {
            Text("Normal").tag("")
            Text("Superscript").tag("superscript")
            Text("Subscript").tag("subscript")
        }
        Toggle("Bold",isOn:$run.bold)
        Toggle("Italic",isOn:$run.italic)
        Toggle("Underline",isOn:$run.underline)
        Toggle("Strike through",isOn:$run.strike)
        Stepper("Size • \(Double(run.halfPoints ?? 22)/2,specifier:"%.1f") pt",value:Binding(get:{run.halfPoints ?? 22},set:{run.halfPoints = $0}),in:2...1638)
        Menu("Font • " + (run.font ?? "Default")) {
            Button("Default") { run.font = nil }
            ForEach(["Arial","Calibri","Georgia","Times New Roman","Courier New"],id:\.self) { name in Button(name) { run.font = name } }
        }
        Menu("Color • " + (run.color ?? "Default")) {
            Button("Default") { run.color = nil }
            Button("Navy") { run.color = "123456" }
            Button("Red") { run.color = "B92222" }
            Button("Teal") { run.color = "007766" }
            Button("Gold") { run.color = "B88720" }
        }
    }
}
