import SwiftUI
import Charts

struct WordAutomation: View {
    @Binding var blocks:[OfficeParagraph]
    @Binding var layout:WordLayout
    @AppStorage("office.recipe") private var saved = Data()
    @State private var recipe = WordRecipe()
    @State private var preview:[OfficeParagraph]?
    @State private var previewLayout = WordLayout()
    @State private var status = ""
    @State private var generating = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Form {
            Section("Reusable formatting") {
                Toggle("Convert # through ###### prefixes to headings",isOn:$recipe.headings)
                Toggle("Style headings in navy",isOn:$recipe.emphasize)
                Toggle("Repeat table headers and stripe rows",isOn:$recipe.banding)
                Toggle("Keep headings with text and rows intact",isOn:$recipe.keepTogether)
                Toggle("Insert static contents at the start",isOn:$recipe.contents)
                Toggle("Number pages",isOn:$recipe.numbers)
                Toggle("Fill {{today}} in text, tables and margins",isOn:$recipe.dateFields)
                Text("Choose contents once per document. A later run adds a new list. Templates and document values are excluded from saved preferences.").font(.caption)
            }
            Section {
                Button("Save these defaults") {
                    do { saved = try JSONEncoder().encode(recipe); status = "Saved on this device." }
                    catch { status = error.localizedDescription }
                }
                Button("Review changes") { review() }
                if generating { ProgressView() }
                if !status.isEmpty { Text(verbatim:status) }
            }
            if let preview {
                Section("Preview • \(preview.count) blocks") {
                    Button("Apply to open document") {
                        layout = previewLayout
                        blocks = preview
                        dismiss()
                    }
                    ForEach(preview.indices,id:\.self) { index in
                        let item = preview[index]
                        Text(verbatim:item.image?.caption ?? item.text).bold(item.heading > 0).lineLimit(4)
                    }
                }
            }
        }
        .navigationTitle("Document automation")
        .disabled(generating)
        .onAppear { if let stored = try? JSONDecoder().decode(WordRecipe.self,from:saved) { recipe = stored } }
        .onChange(of:recipe) { _,_ in preview = nil; status = "" }
    }

    private func review() {
        generating = true
        let source = blocks, paper = layout, settings = recipe
        Task {
            defer { generating = false }
            do {
                let (updated,format) = try await Task.detached {
                    let (updated,format) = try settings.apply(source,layout:paper,date:Date.now.formatted(date:.long,time:.omitted))
                    _ = try OfficeXML.export(text:updated.map(\.text).joined(separator:"\n"),sheets:[],word:true,styled:updated,layout:format)
                    return (updated,format)
                }.value
                preview = updated
                previewLayout = format
                status = "DOCX round trip verified. Apply to continue editing or go back to discard."
            } catch { status = error.localizedDescription }
        }
    }
}

struct WordChartObject: View {
    let tables:[OfficeParagraph]
    let append:(OfficeParagraph)->Void
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var column = 1
    @State private var title = "Comparison"
    @State private var line = false
    @State private var status = ""

    private struct Point: Identifiable {
        let id:Int
        let label:String
        let value:Double
    }
    private var points:[Point] {
        guard tables.indices.contains(index), let rows = tables[index].table else { return [] }
        let data = rows.dropFirst(tables[index].headerRow ? 1 : 0)
        var values = [Point]()
        for (i,row) in data.enumerated() {
            guard row.indices.contains(column), !row[0].isEmpty, let value = Double(row[column]), value.isFinite,
                  abs(value) <= 1e12, !values.contains(where:{ $0.label == row[0] }) else { return [] }
            values.append(Point(id:i,label:row[0],value:value))
        }
        return values
    }

    var body: some View {
        let values = points
        Form {
            Section("Source table") {
                Text("Use 2–20 rows with unique labels in the first column and plain numbers in the selected column. Edit the table to update the source.").font(.caption)
                Picker("Table",selection:$index) {
                    ForEach(tables.indices,id:\.self) { i in
                        Text("Table \(i+1) • "+String(tables[i].text.prefix(26))).tag(i)
                    }
                }
                Stepper("Value column \(column+1)",value:$column,in:1...7)
                TextField("Title",text:$title)
                Toggle("Line chart",isOn:$line)
            }
            if (2...20).contains(values.count) {
                Section("Preview") {
                    graph(values).frame(height:230)
                    Button("Insert chart as embedded PNG") { insert(values) }
                }
            } else { Text("Check the row count, labels and data column.") }
            if !status.isEmpty { Text(status) }
        }.navigationTitle("Chart from table")
    }
    private func graph(_ values:[Point]) -> some View {
        VStack(alignment:.leading) {
            Text(verbatim:title).font(.title2.bold())
            Chart(values) { point in
                if line {
                    LineMark(x:.value("Label",point.label),y:.value("Value",point.value)).symbol(.circle)
                } else {
                    BarMark(x:.value("Label",point.label),y:.value("Value",point.value)).cornerRadius(3)
                }
            }.foregroundStyle(Color.indigo)
        }.padding().background(Color.white).foregroundStyle(Color.black).environment(\.colorScheme,.light)
    }
    @MainActor private func insert(_ values:[Point]) {
        let renderer = ImageRenderer(content:graph(values).frame(width:760,height:420))
        renderer.scale = 2
        do {
            guard let bytes = renderer.uiImage?.pngData() else { throw OfficeIssue.incompatible }
            let picture = try WordImage(bytes:bytes,caption:String(title.prefix(80)),width:5486400,height:3032000)
            append(OfficeParagraph(alignment:"center",image:picture))
            dismiss()
        } catch { status = error.localizedDescription }
    }
}
