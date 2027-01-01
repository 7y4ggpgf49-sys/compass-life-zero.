import SwiftUI

struct LifeProjectFill:View {
    @Binding var entry:LifeEntry
    let extracted:String
    @Environment(\.orbitSession) private var friday
    @State private var showing = false
    @State private var baseline:LifeEntry?
    @State private var applied:LifeEntry?
    @State private var before:LifeEntry?
    @State private var text = ""
    @State private var edits = [String:String]()
    @State private var issues = Set<String>()
    @State private var message = ""
    @State private var key = ""

    var body:some View {
        Button("Ask Friday to Fill This",systemImage:"sparkles") {
            baseline = entry
            edits = [:]; issues = []; text = ""; message = ""
            key = LifeProjectDraft(original:entry).missing.first ?? ""
            showing = true
        }
        .disabled(LifeProjectDraft(original:entry).missing.isEmpty)
        .orbitSheet(isPresented:$showing) {
            if let baseline { editor(LifeProjectDraft(original:baseline)) }
        }
        if applied == entry,let before {
            Button("Undo draft fill") {
                entry = before
                self.before = nil; applied = nil
            }
        }
    }

    private func editor(_ review:LifeProjectDraft) -> some View {
        NavigationStack {
            Form {
                Section(review.original.kind.form.label) {
                    Text("Only empty fields are available. Check numbers, units and dates before saving. Nothing leaves this device.")
                    TextField("Paste lines such as Title: My plan",text:$text,axis:.vertical).lineLimit(2...6)
                    Button("Read pasted fields") { scan(text,review) }.disabled(text.isEmpty)
                    if !entry.notes.isEmpty { Button("Read fields from notes") { scan(entry.notes,review) } }
                    if !extracted.isEmpty && entry.notes != extracted {
                        Button("Read imported text") { scan(extracted,review) }
                    }
                }
                Section("One field at a time") {
                    Picker("Field",selection:$key) {
                        ForEach(review.missing,id:\.self) { name in Text(name).tag(name) }
                    }
                    TextField(key,text:binding(key),axis:.vertical)
                    Button("Ask about this field") { friday?.say(question) }.disabled(friday == nil)
                    Button("Next missing field") {
                        let remaining = review.missing.filter { (edits[$0] ?? "").isEmpty && $0 != key }
                        if let next = remaining.first { key = next }
                        else { message = "No other empty fields. Review the draft below." }
                    }
                }
                Section("Review changes") {
                    ForEach(review.missing.filter { !(edits[$0] ?? "").isEmpty },id:\.self) { name in
                        LabeledContent(name,value:edits[name] ?? "")
                            .contextMenu { Button("Leave empty") { edits[name] = nil } }
                    }
                    if !issues.isEmpty { Text("Conflicting values. Enter your choice for " + issues.sorted().joined(separator:", ")).foregroundStyle(.secondary) }
                    if !message.isEmpty { Text(message) }
                    Button("Apply to draft") {
                        do {
                            let next = try review.applying(edits.filter { !$0.value.isEmpty },to:entry)
                            before = entry; applied = next; entry = next
                            showing = false
                        } catch { message = error.localizedDescription }
                    }.disabled(!issues.isEmpty || !edits.values.contains(where:{ !$0.isEmpty }))
                }
            }
            .navigationTitle("Fill with Friday")
            .scrollDismissesKeyboard(.interactively)
            .toolbar { ToolbarItem(placement:.cancellationAction) { Button("Cancel") { showing = false } } }
        }
    }
    private var question:String { "What should I enter for " + key + "?" }
    private func binding(_ name:String) -> Binding<String> {
        Binding(get:{ edits[name] ?? "" },set:{ edits[name] = $0; issues.remove(name); message = "" })
    }
    private func scan(_ input:String,_ review:LifeProjectDraft) {
        let result = review.extract(input)
        issues.formUnion(result.conflicts)
        for (field,value) in result.values {
            if let prior = edits[field],prior != value { issues.insert(field) }
            else if !issues.contains(field) { edits[field] = value }
        }
        for name in issues { edits[name] = nil }
        key = review.missing.first(where:issues.contains) ?? review.missing.first(where:{ edits[$0] == nil }) ?? key
        message = result.values.isEmpty ? "Use one field label and value per line, separated by a colon." : "Review the extracted values below."
    }
}
