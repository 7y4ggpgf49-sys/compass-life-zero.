import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct CompassRTFDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.rtf] }
    let data: Data

    init(data: Data) { self.data = data }

    init(text: String) throws {
        let attributed = NSAttributedString(string: text)
        data = try attributed.data(
            from: NSRange(location: 0, length: attributed.length),
            documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf]
        )
    }

    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents,
              contents.count <= 1_000_000 else {
            throw CocoaError(.fileReadCorruptFile)
        }
        data = contents
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private struct CompassStudioOfficeFileDocument: FileDocument {
    static var readableContentTypes: [UTType] {
        [UTType(filenameExtension: "docx") ?? .data, UTType(filenameExtension: "xlsx") ?? .data]
    }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let contents = configuration.file.regularFileContents,
              contents.count <= 20 * 1024 * 1024 else { throw CocoaError(.fileReadCorruptFile) }
        data = contents
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

struct CompassStudioView: View {
    @Environment(\.modelContext) private var context
    @Query private var all: [CompassEntry]
    @State private var documentTitle = ""
    @State private var bodyText = ""
    @State private var template = "Blank"
    @State private var folder = "Personal"
    @State private var folderFilter = "All"
    @State private var importing = false
    @State private var exporting = false
    @State private var exportingRTF = false
    @State private var exportRTFDocument = CompassRTFDocument(data: Data())
    @State private var exportingOffice = false
    @State private var officeExportDocument = CompassStudioOfficeFileDocument(data: Data())
    @State private var officeExportType: UTType = UTType(filenameExtension: "docx") ?? .data
    @State private var officeExportExtension = "docx"
    @State private var showingPreview = false
    @State private var findText = ""
    @State private var replaceText = ""
    @State private var confirmClear = false
    @State private var pendingProjectDelete: CompassEntry?
    @State private var exportExtension = "txt"
    @State private var status = "Create a text or Markdown draft. Files stay on this iPhone until you export them."

    private var projects: [CompassEntry] {
        all.filter { $0.moduleID == "studio" }.sorted { $0.updatedAt > $1.updatedAt }
    }
    private var visibleProjects: [CompassEntry] {
        projects.filter { folderFilter == "All" || projectFolder($0) == folderFilter }
    }
    private var wordCount: Int { bodyText.split(whereSeparator: \.isWhitespace).count }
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
                Picker("Template", selection: $template) {
                    ForEach(["Blank", "Daily note", "Meeting notes", "Project brief", "Workout log", "Research summary"], id: \.self) { Text($0) }
                }
                Button("Load template") { loadTemplate() }
                Picker("Save in folder", selection: $folder) {
                    ForEach(["Personal", "Work", "Projects", "Research", "Finance"], id: \.self) { Text($0) }
                }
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
                Button {
                    do {
                        exportRTFDocument = try CompassRTFDocument(text: bodyText)
                        exportingRTF = true
                    } catch {
                        status = "RTF export failed."
                    }
                } label: {
                    Label("Export as rich text (RTF)", systemImage: "doc.richtext")
                }
                .disabled(bodyText.isEmpty || bodyText.utf8.count > 1_000_000)
                Button { prepareOfficeExport("docx") } label: {
                    Label("Export as DOCX", systemImage: "doc.richtext")
                }
                .disabled(bodyText.isEmpty || bodyText.utf8.count > 1_000_000)
                Button { prepareOfficeExport("xlsx") } label: {
                    Label("Export as XLSX", systemImage: "tablecells")
                }
                .disabled(bodyText.isEmpty || bodyText.utf8.count > 1_000_000)
                Button("Clear editor", role: .destructive) { confirmClear = true }
            }
            Section("Image tools") {
                NavigationLink {
                    CompassImageEditorView()
                } label: {
                    Label("Open image editor", systemImage: "photo")
                }
                Text("Crop and advanced layout tools are still in progress. Current image tools provide local filters, brightness, saturation, rotation and PNG export.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Saved projects") {
                Picker("Folder", selection: $folderFilter) {
                    Text("All folders").tag("All")
                    ForEach(["Personal", "Work", "Projects", "Research", "Finance"], id: \.self) { Text($0) }
                }
                if visibleProjects.isEmpty {
                    Text("No saved Studio documents yet.").foregroundStyle(.secondary)
                }
                ForEach(visibleProjects) { project in
                    Button {
                        documentTitle = project.title
                        bodyText = project.details
                        showingPreview = false
                        status = "Loaded \(project.title)."
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(project.title).font(.headline)
                            Text("\(projectFolder(project)) · \(project.details.count.formatted()) characters · \(project.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .swipeActions {
                        Button("Delete", role: .destructive) { pendingProjectDelete = project }
                    }
                }
            }
            Section("Status") {
                Text(status).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Studio")
        .confirmationDialog("Delete this saved Studio document?", isPresented: Binding(
            get: { pendingProjectDelete != nil },
            set: { if !$0 { pendingProjectDelete = nil } }
        ), titleVisibility: .visible) {
            Button("Delete document", role: .destructive) {
                if let project = pendingProjectDelete {
                    do {
                        try CompassDeletionService.delete([project], from: context)
                        status = "Saved document deleted."
                    } catch {
                        status = "Document could not be deleted. The saved copy was retained."
                    }
                }
                pendingProjectDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingProjectDelete = nil }
        } message: {
            Text("This permanently removes the selected saved document from this iPhone.")
        }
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
        .fileImporter(isPresented: $importing,
                      allowedContentTypes: [.plainText, UTType.rtf,
                                            UTType(filenameExtension: "docx") ?? .data,
                                            UTType(filenameExtension: "xlsx") ?? .data],
                      allowsMultipleSelection: false) { result in
            do {
                guard let url = try result.get().first else { return }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let data = try Data(contentsOf: url, options: [.mappedIfSafe])
                let ext = url.pathExtension.lowercased()
                let text: String
                if ext == "docx" {
                    text = try CompassOfficeDocumentService.importDOCX(data)
                } else if ext == "xlsx" {
                    text = try CompassOfficeDocumentService.importXLSX(data)
                } else if ext == "rtf" {
                    guard data.count <= 1_000_000 else { status = "RTF file exceeds the 1 MB limit."; return }
                    let attributed = try NSAttributedString(
                        data: data,
                        options: [.documentType: NSAttributedString.DocumentType.rtf],
                        documentAttributes: nil
                    )
                    text = attributed.string
                } else {
                    guard data.count <= 1_000_000, let decoded = String(data: data, encoding: .utf8) else {
                        status = "Text files must be UTF-8 and no larger than 1 MB."
                        return
                    }
                    text = decoded
                }
                bodyText = text
                if documentTitle.isEmpty { documentTitle = url.deletingPathExtension().lastPathComponent }
                showingPreview = false
                status = "\(ext.uppercased()) imported locally. Review the converted text before saving."
            } catch {
                status = "Import failed. The file may be unsupported, damaged or encrypted."
            }
        }
        .fileExporter(isPresented: $exporting, document: CompassTextDocument(text: bodyText),
                      contentType: .plainText, defaultFilename: exportName + "." + exportExtension) { result in
            switch result {
            case .success: status = "TXT exported. The file is not encrypted."
            case .failure: status = "Export failed or was cancelled."
            }
        }
        .fileExporter(isPresented: $exportingRTF, document: exportRTFDocument,
                      contentType: .rtf, defaultFilename: exportName + ".rtf") { result in
            switch result {
            case .success: status = "Rich text exported as RTF. Formatting uses the native document renderer."
            case .failure: status = "RTF export failed or was cancelled."
            }
        }
        .fileExporter(isPresented: $exportingOffice, document: officeExportDocument,
                      contentType: officeExportType,
                      defaultFilename: exportName + "." + officeExportExtension) { result in
            switch result {
            case .success: status = "\(officeExportExtension.uppercased()) exported. Office formatting is limited to supported text and cell structure."
            case .failure: status = "Office document export failed or was cancelled."
            }
        }
    }

    private func prepareOfficeExport(_ ext: String) {
        do {
            let data: Data
            if ext == "docx" {
                data = try CompassOfficeDocumentService.exportDOCX(bodyText)
                officeExportType = UTType(filenameExtension: "docx") ?? .data
            } else {
                data = try CompassOfficeDocumentService.exportXLSX(bodyText)
                officeExportType = UTType(filenameExtension: "xlsx") ?? .data
            }
            officeExportDocument = CompassStudioOfficeFileDocument(data: data)
            officeExportExtension = ext
            exportingOffice = true
        } catch {
            status = "Could not create the Office document. Check the content size and try again."
        }
    }

    private func projectFolder(_ project: CompassEntry) -> String {
        guard project.category.hasPrefix("Studio:") else { return "Personal" }
        return String(project.category.dropFirst("Studio:".count))
    }

    private func loadTemplate() {
        let templates: [String: (String, String)] = [
            "Daily note": ("Daily note", "# Daily note\n\n## Priorities\n- \n\n## Notes\n\n## Next action\n"),
            "Meeting notes": ("Meeting notes", "# Meeting notes\n\nDate:\nAttendees:\n\n## Agenda\n\n## Decisions\n\n## Action items\n- [ ] "),
            "Project brief": ("Project brief", "# Project brief\n\n## Objective\n\n## Scope\n\n## Milestones\n\n## Risks\n\n## Next steps\n"),
            "Workout log": ("Workout log", "# Workout log\n\nDate:\n\n## Warm-up\n\n## Main work\n\n## Sets and reps\n\n## Notes\n"),
            "Research summary": ("Research summary", "# Research summary\n\n## Question\n\n## Key findings\n\n## Sources to verify\n\n## Open questions\n")
        ]
        guard let value = templates[template] else {
            status = "Blank template selected."
            return
        }
        documentTitle = value.0
        bodyText = value.1
        showingPreview = false
        status = "\(template) template loaded. Edit before saving."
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
            existing.category = "Studio:\(folder)"
            status = "Updated the existing local Studio document."
        } else {
            context.insert(CompassEntry(moduleID: "studio", title: cleanTitle, details: bodyText, category: "Studio:\(folder)"))
            status = "Saved a new local Studio document."
        }
        CompassNativeHaptics.success()
        documentTitle = ""
        bodyText = ""
        findText = ""
        replaceText = ""
        showingPreview = false
    }
}
