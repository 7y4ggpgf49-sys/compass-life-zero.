import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import PDFKit

struct ResearchFiling: View {
    let content: String
    @Environment(\.modelContext) private var context
    @State private var folder = ""
    @State private var message = ""
    @Query(sort: \DailyRecord.category) private var rows: [DailyRecord]
    static let prefix = "Research • "
    private var folders: [String] {
        Set(rows.filter { $0.category.hasPrefix(Self.prefix) }
            .map { String($0.category.dropFirst(Self.prefix.count)) }).sorted()
    }

    var body: some View {
        DisclosureGroup("File in a research folder") {
            if !folders.isEmpty {
                Menu("Existing folders") {
                    ForEach(folders, id: \.self) { name in Button(name) { folder = name } }
                }
            }
            TextField("Folder name", text: $folder).guideField("Folder name",empty:folder.isEmpty)
            Button("Save local copy") {
                let name = folder.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty, name.count <= 60 else { message = "Enter a folder name up to 60 characters."; return }
                let category = Self.prefix + name
                guard !rows.contains(where: { $0.category == category && $0.note == content }) else {
                    message = "This report is already in this folder."
                    return
                }
                let store = ModelContext(context.container)
                store.insert(DailyRecord(category, content, 0))
                do { try store.save(); message = "Saved to " + name }
                catch { message = error.localizedDescription }
            }
            if !message.isEmpty { Text(message).font(.caption) }
        }
        .onChange(of: content) { _, _ in message = "" }
    }
}

struct DocumentIndex: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \DailyRecord.created, order: .reverse) private var rows: [DailyRecord]
    @State private var category = ""
    @State private var search = ""
    @State private var importing = false
    @State private var status = ""
    @State private var busy = false
    @State private var removing: DailyRecord?
    @State private var filterTag = ""
    @State private var duplicatesOnly = false
    @State private var order = "Newest"
    private let included = ["Draft", "Mission report", "Chat archive", "Evidence review", "Indexed document", "Knowledge"]
    private func ordered(_ items: [DailyRecord]) -> [DailyRecord] {
        switch order {
        case "Oldest": return Array(items.reversed())
        case "Alphabetical": return items.sorted { $0.note.localizedStandardCompare($1.note) == .orderedAscending }
        case "Largest text": return items.sorted { $0.note.utf8.count > $1.note.utf8.count }
        default: return items
        }
    }

    private var documents: [DailyRecord] {
        rows.filter { included.contains($0.category) || $0.category.hasPrefix(ResearchFiling.prefix) }
    }

    var body: some View {
        let items = documents
        let counts = duplicatesOnly ? Dictionary(grouping: items, by: \.note).mapValues { $0.count } : [:]
        let filtered = items.filter { row in
            (!duplicatesOnly || (counts[row.note] ?? 0) > 1) &&
            (filterTag.isEmpty || (row.documentTags ?? []).contains(filterTag)) &&
            (category.isEmpty || category == row.category) &&
            (search.isEmpty || row.note.localizedCaseInsensitiveContains(search) || row.category.localizedCaseInsensitiveContains(search))
        }
        let found = ordered(filtered)
        CompassList {
            Section {
                Picker("Order", selection: $order) {
                    ForEach(["Newest", "Oldest", "Alphabetical", "Largest text"], id: \.self) { Text($0) }
                }
                Toggle("Only matching text copies", isOn: $duplicatesOnly)
                Picker("Tag",selection:$filterTag) {
                    Text("All tags").tag("")
                    ForEach(Set(items.flatMap { $0.documentTags ?? [] } + [filterTag]).sorted().filter { !$0.isEmpty },id:\.self) { tag in
                        Text(tag).tag(tag)
                    }
                }
                Picker("Collection", selection: $category) {
                    Text("All documents").tag("")
                    ForEach(Set(items.map(\.category)).sorted(), id: \.self) { name in Text(name).tag(name) }
                }
                Button("Index text from Files") { importing = true }.disabled(busy)
                if busy { ProgressView() }
                if !status.isEmpty { Text(status).font(.caption) }
            } footer: {
                Text("Indexes saved drafts, reports, chats and selected files. Imports store extracted text in Daily log, including private details. Originals remain in Files. Text, PDF, DOCX, XLSX and CSV up to 5 MB.")
            }
            Section("\(found.count) results") {
                if found.isEmpty && !busy {
                    if items.isEmpty { ContentUnavailableView("No indexed documents",systemImage:"doc.text.magnifyingglass") }
                    else { Button("Reset document filters") { search = ""; duplicatesOnly = false; filterTag = ""; category = "" } }
                }
                ForEach(found) { row in
                    NavigationLink {
                        IndexedDocumentView(row: row)
                    } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            if duplicatesOnly {
                                Text("\(counts[row.note] ?? 0) matches across collections").font(.caption)
                            }
                            Text(row.category).font(.caption).foregroundStyle(.yellow)
                            Text(String(row.note.prefix(160))).lineLimit(2)
                            Text(row.created.formatted()).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    .swipeActions {
                        if row.category.hasPrefix(ResearchFiling.prefix) || row.category == "Indexed document" {
                            Button("Delete copy", role: .destructive) { removing = row }
                        }
                    }
                }
            }
        }
        .pageIdentity("DocumentIndex").navigationTitle("Document library")
        .searchable(text: $search, prompt: "Text, source URL or collection")
        .confirmationDialog("Delete this saved text copy?", isPresented: Binding(
            get: { removing != nil }, set: { if !$0 { removing = nil } }
        ), presenting: removing) { item in
            Button("Delete local copy", role: .destructive) {
                context.delete(item)
                do { try context.save(); category = "" }
                catch { context.rollback(); status = error.localizedDescription }
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf, .plainText, .commaSeparatedText] + ["docx","xlsx"].compactMap { UTType(filenameExtension: $0) }) { result in
            Task { await index(result) }
        }
    }

    private func index(_ result: Result<URL, Error>) async {
        busy = true
        defer { busy = false }
        do {
            let url = try result.get()
            let text = try await Task.detached(priority: .userInitiated) { try Self.extract(url) }.value
            let copy = url.lastPathComponent + "\n\n" + text
            guard !documents.contains(where: { $0.category == "Indexed document" && $0.note == copy })
            else { status = "This text is already indexed."; return }
            let store = ModelContext(context.container)
            store.insert(DailyRecord("Indexed document", copy, 0))
            try store.save()
            category = "Indexed document"; search = ""; status = "Text copy indexed."
        } catch { status = error.localizedDescription }
    }

    nonisolated private static func extract(_ url: URL) throws -> String {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let data = try handle.read(upToCount: 5_000_001), data.count <= 5_000_000 else { throw CocoaError(.fileReadTooLarge) }
        let ext = url.pathExtension.lowercased()
        let text: String
        switch ext {
        case "pdf":
            guard let pdf = PDFDocument(data: data), !pdf.isLocked, pdf.allowsCopying, pdf.pageCount <= 100 else {
                throw CocoaError(.fileReadNoPermission)
            }
            var body = ""
            for i in 0..<pdf.pageCount {
                body += (pdf.page(at: i)?.string ?? "") + "\n"
                guard body.utf8.count <= 300_000 else { throw CocoaError(.fileReadTooLarge) }
            }
            text = body
        case "docx", "xlsx":
            let reader = OfficeReader()
            try reader.read(data, word: ext == "docx")
            if ext == "docx" {
                text = reader.text
            } else {
                var lines: [String] = []
                for sheet in reader.sheets {
                    lines.append("Worksheet • " + sheet.name)
                    for (index, value) in sheet.cells.enumerated() where !value.isEmpty {
                        lines.append(OfficeSheet.address(index) + " " + value)
                    }
                }
                text = lines.joined(separator: "\n")
            }
        default: text = String(data: data, encoding: .utf8) ?? ""
        }
        guard text.utf8.count <= 300_000 else { throw CocoaError(.fileReadTooLarge) }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw NSError(domain: "Compass", code: 50, userInfo: [NSLocalizedDescriptionKey: "No readable text. Try an unlocked text PDF or a UTF-8 text file."])
        }
        return text
    }
}

private struct IndexedDocumentView: View {
    let row: DailyRecord
    @Environment(\.modelContext) private var context
    @State private var tags = ""
    @State private var file: StudioDocument?
    @State private var export = false
    @State private var status = ""
    @State private var busy = false

    var body: some View {
        CompassList {
            VStack(alignment:.leading,spacing:8) {
                Text(row.created.formatted()).font(.caption)
                Text("\(row.note.count) characters · \(row.note.utf8.count.formatted()) bytes").monospacedDigit()
                if let tags = row.documentTags,!tags.isEmpty {
                    ScrollView(.horizontal,showsIndicators:false) {
                        HStack { ForEach(tags.indices,id:\.self) { index in
                            Text(tags[index]).font(.caption).padding(8).compassCard()
                        } }
                    }
                }
            }.padding().compassCard()
            Section {
                TextField("Local tags, comma separated",text:$tags).guideField("Local tags, comma separated",empty:tags.isEmpty)
                    .onAppear { tags = (row.documentTags ?? []).joined(separator:", ") }
                Button("Save local tags") {
                    let values = tags.split(separator:",").map { $0.trimmingCharacters(in:.whitespacesAndNewlines).lowercased() }.filter { !$0.isEmpty }
                    guard values.count <= 20, values.allSatisfy({ $0.count <= 48 }) else { status = "Use up to 20 tags of 48 characters each."; return }
                    row.documentTags = Set(values).sorted()
                    do { try context.save(); status = "Tags saved on this device." }
                    catch { context.rollback(); status = error.localizedDescription }
                }
                DisclosureGroup("Opening passages") {
                    Text(row.note.split(separator:"\n").prefix(3).map { String($0.prefix(500)) }.joined(separator:"\n")).textSelection(.enabled)
                }
                ShareLink(item: row.note)
                Button("Print") {
                    do {
                        let printer = UIPrintInteractionController.shared
                        printer.printingItem = try StudioDocument(text:row.note,pdf:true).data
                        printer.present(animated:true)
                    } catch { status = error.localizedDescription }
                }
                Button("Export text as PDF") {
                    let text = row.note
                    busy = true
                    Task {
                        defer { busy = false }
                        do {
                            file = try await Task.detached { try StudioDocument(text: text, pdf: true) }.value
                            export = true
                        } catch { status = error.localizedDescription }
                    }
                }.disabled(busy)
                if busy { ProgressView() }
                if !status.isEmpty { Text(status) }
                ResearchFiling(content: row.note)
            }
            Text(verbatim: row.note).textSelection(.enabled)
        }
        .pageIdentity("IndexedDocumentView").navigationTitle(row.category)
        .fileExporter(isPresented: $export, document: file, contentType: .pdf, defaultFilename: "Compass-copy") { result in
            do { _ = try result.get(); status = "PDF saved." } catch { status = error.localizedDescription }
            file = nil
        }
    }
}
