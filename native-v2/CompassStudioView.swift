import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct CompassStudioView: View {
    @Environment(\.modelContext) private var context
    @Query private var all: [CompassEntry]
    @State private var documentTitle = ""
    @State private var bodyText = ""
    @State private var importing = false
    @State private var exporting = false
    @State private var showingPreview = false
    @State private var findText = ""
    @State private var replaceText = ""
    @State private var confirmClear = false
    @State private var exportExtension = "txt"
    @State private var status = "Create a text or Markdown draft. Files stay on this iPhone until you export them."

    private var projects: [CompassEntry] {
        all.filter { $0.moduleID == "studio" }.sorted { $0.updatedAt > $1.updatedAt }
    }
    private var wordCount: Int { bodyText.split(whereSeparator: \\.isWhitespace).count }
    private var lineCount: Int { bodyText.isEmpty ? 0 : bodyText.components(separatedBy: .newlines).count }
    private var readingMinutes: Int { max(1, Int(ceil(Double(wordCount) / 200.0))) }
    private var findCount: Int {
        guard !findText.isEmpty else { return 0 }
        return bodyText.components(separatedBy: findText).count - 1
    }

    var body: some View {
        Form {
            Section("Document") {
                TextField("Document name", text: $documentTitle)
                Picker("Editor mode", selection: $showingPreview) {
                    Text("Edit").tag(false)
                    Text("Preview").tag(true)
                }
                .pickerStyle(.segmented)
                if showingPreview {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 12) {
                            if bodyText.isEmpty {
                                Text("Your Markdown preview will appear here.")
                                    .foregroundStyle(.secondary)
                            } else {
                                Text(.init(bodyText))
                                    .textSelection(.enabled)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                            }
                        }
                        .padding(.vertical, 8)
                    }
                    .frame(minHeight: 240, maxHeight: 420)
                } else {
                    TextEditor(text: $bodyText)
                        .frame(minHeight: 240)
                        .font(.system(.body, design: .monospaced))
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            formatButton("Heading", insertion: "# ", placeholder: "Heading")
                            formatButton("Bold", insertion: "**", closing: "**", placeholder: "text")
                            formatButton("Italic", insertion: "*", closing: "*", placeholder: "text")
                            formatButton("List", insertion: "- ", placeholder: "List item")
                            formatButton("Quote", insertion: "> ", placeholder: "Quote")
                            formatButton("Code", insertion: "`", closing: "`", placeholder: "code")
                        }
                    }
                }
                HStack {
                    Text("\(bodyText.count.formatted()) characters")
                    Spacer()
                    Text("\(bodyText.utf8.count.formatted()) bytes")
                }
                .font(.caption).foregroundStyle(.secondary)
                HStack {
                    Label("\(wordCount) words", systemImage: "text.word.spacing")
                    Spacer()
                    Text("\(lineCount) lines · ~\(readingMinutes) min read")
                }
                .font(.caption).foregroundStyle(.secondary)
                TextField("Find text", text: $findText)
                TextField("Replace with", text: $replaceText)
                HStack {
                    Text("\(findCount) matches").font(.caption).foregroundStyle(.secondary)
                    Spacer()
                    Button("Replace all") {
                        let matches = findCount
                        guard !findText.isEmpty, matches > 0 else { return }
                        let next = bodyText.replacingOccurrences(of: findText, with: replaceText)
                        guard next.utf8.count <= 1_000_000 else {
                            status = "Replacement would exceed the 1 MB document limit."
                            return
                        }
                        bodyText = next
                        status = "Replaced \(matches) matching text occurrences."
                    }
                    .disabled(findText.isEmpty || findCount == 0)
                }
                Button { importing = true } label: {
                    Label("Import text file", systemImage: "doc.text")
                }
                Button { saveProject() } label: {
                    Label("Save to Studio library", systemImage: "tray.and.arrow.down")
                }
                .disabled(cleanTitle.isEmpty || bodyText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || bodyText.utf8.count > 1_000_000)
                Button {
                    exportExtension = "txt"
                    exporting = true
                } label: {
                    Label("Export as TXT", systemImage: "square.and.arrow.up")
                }
                .disabled(bodyText.isEmpty || bodyText.utf8.count > 1_000_000)
                Button {
                    exportExtension = "md"
                    exporting = true
                } label: {
                    Label("Export as Markdown", systemImage: "doc.text")
                }
                .disabled(bodyText.isEmpty || bodyText.utf8.count > 1_000_000)
                Button("Clear editor", role: .destructive) { confirmClear = true }
            }
            Section("Saved projects") {
                if projects.isEmpty {
                    Text("No saved Studio documents yet.").foregroundStyle(.secondary)
                }
                ForEach(projects) { project in
                    Button {
                        documentTitle = project.title
                        bodyText = project.details
                        showingPreview = false
                        status = "Loaded \(project.title)."
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(project.title).font(.headline)
                            Text("\(project.details.count.formatted()) characters · \(project.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button("Delete", role: .destructive) { context.delete(project) }
                    }
                }
            }
            Section("Status") {
                Text(status).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Studio")
        .confirmationDialog("Clear the current document?", isPresented: $confirmClear) {
            Button("Clear editor", role: .destructive) {
                bodyText = ""
                documentTitle = ""
                findText = ""
                replaceText = ""
                status = "Editor cleared. Saved library documents were not changed."
            }
            Button("Cancel", role: .cancel) { }
        } message: {
            Text("This clears only the unsaved editor contents.")
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.plainText], allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url)
                guard data.count <= 1_000_000, let text = String(data: data, encoding: .utf8) else {
                    status = "File exceeds 1 MB or is not UTF-8 text."
                    return
                }
                bodyText = text
                if documentTitle.isEmpty { documentTitle = url.deletingPathExtension().lastPathComponent }
                showingPreview = false
                status = "Text imported locally. Save it to the Studio library when ready."
            } catch {
                status = "Import failed or was cancelled."
            }
        }
        .fileExporter(isPresented: $exporting, document: CompassTextDocument(text: bodyText),
                      contentType: .plainText, defaultFilename: exportName + "." + exportExtension) { result in
            switch result {
            case .success: status = "TXT exported. The file is not encrypted."
            case .failure: status = "Export failed or was cancelled."
            }
        }
    }

    private func formatButton(_ title: String, insertion: String, closing: String = "", placeholder: String) -> some View {
        Button(title) {
            bodyText += (bodyText.isEmpty || bodyText.hasSuffix("\n") ? "" : "\n") + insertion + placeholder + closing
        }
        .buttonStyle(.bordered)
        .font(.caption)
    }

    private var cleanTitle: String {
        documentTitle.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var exportName: String {
        let safe = cleanTitle.isEmpty ? "Compass-document" : cleanTitle
        let result = String(safe.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }.prefix(64))
        return result.isEmpty ? "Compass-document" : result
    }

    private func saveProject() {
        guard !cleanTitle.isEmpty, !bodyText.isEmpty, bodyText.utf8.count <= 1_000_000 else { return }
        if let existing = projects.first(where: { $0.title.localizedCaseInsensitiveCompare(cleanTitle) == .orderedSame }) {
            existing.details = bodyText
            existing.updatedAt = .now
            existing.category = "Text document"
            status = "Updated the existing local Studio document."
        } else {
            context.insert(CompassEntry(moduleID: "studio", title: cleanTitle, details: bodyText, category: "Text document"))
            status = "Saved a new local Studio document."
        }
        documentTitle = ""
        bodyText = ""
        findText = ""
        replaceText = ""
        showingPreview = false
    }
}
