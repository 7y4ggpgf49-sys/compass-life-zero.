import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct LetterAttachment: Identifiable {
    let id = UUID()
    let name: String
    let mime: String
    let bytes: Data
    static let types: [UTType] = [.pdf, .plainText, .jpeg, .png, .commaSeparatedText]

    static func read(_ url: URL) throws -> Self {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let type = UTType(filenameExtension: url.pathExtension), types.contains(type),
              let mime = type.preferredMIMEType,
              url.lastPathComponent.rangeOfCharacter(from: .controlCharacters) == nil
        else { throw CocoaError(.fileReadUnsupportedScheme) }
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        guard let bytes = try handle.read(upToCount: 5_000_001), !bytes.isEmpty, bytes.count <= 5_000_000 else {
            throw CocoaError(.fileReadTooLarge)
        }
        return Self(name: url.lastPathComponent, mime: mime, bytes: bytes)
    }
}

struct AttachmentPanel: View {
    @Binding var attachments: [LetterAttachment]
    @State private var picking = false
    @State private var busy = false
    @State private var status = ""

    var body: some View {
        Section {
            Button("Attach from Files") { picking = true }.disabled(busy || attachments.count >= 5)
            if busy { ProgressView() }
            ForEach(attachments) { item in
                HStack {
                    VStack(alignment: .leading) {
                        Text(item.name)
                        Text(ByteCountFormatter.string(fromByteCount: Int64(item.bytes.count), countStyle: .file)).font(.caption)
                    }
                    Spacer()
                    Button("Remove", role: .destructive) { attachments.removeAll { $0.id == item.id } }
                }
            }
            if !status.isEmpty { Text(status) }
        } footer: {
            Text("Up to five files, 5 MB total. Original PDF, TXT, CSV, JPEG and PNG files may contain private metadata. Verify attachments in Apple Mail.")
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: LetterAttachment.types) { result in
            Task {
                busy = true
                defer { busy = false }
                do {
                    let url = try result.get()
                    let file = try await Task.detached { try LetterAttachment.read(url) }.value
                    guard file.bytes.count + attachments.reduce(0, { $0 + $1.bytes.count }) <= 5_000_000,
                          !attachments.contains(where: { $0.name == file.name }) else {
                        status = "Use unique filenames and stay under 5 MB total."; return
                    }
                    attachments.append(file)
                    status = ""
                } catch { status = error.localizedDescription }
            }
        }
    }
}

struct CorrespondenceShelf: View {
    @Environment(\.modelContext) private var db
    @Query(sort: \DailyRecord.created, order: .reverse) private var rows: [DailyRecord]
    let subject: String
    let message: String
    var restoreLabel = "Use in composer"
    let restore: (String, String) -> Void
    @State private var search = ""
    @AppStorage("saved.Correspondence.kind") private var kind = "Mail draft"
    @State private var status = ""
    @State private var deletion: DailyRecord?
    private let kinds = ["Mail draft", "Message template", "Waiting for reply", "Needs response", "Resolved correspondence"]

    var body: some View {
        DisclosureGroup("Saved drafts and correspondence") {
            Picker("Folder", selection: $kind) {
                ForEach(kinds, id: \.self) { Text($0) }
            }
            Text("Stores the subject and message in Daily log. Recipients and attachments are excluded. No changes are made to Gmail.").font(.caption)
            Button("Save local copy") { save() }
                .disabled(message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            if !status.isEmpty { Text(status).font(.caption) }
            TextField("Search this folder", text: $search)
            ForEach(rows.filter { $0.category == kind && (search.isEmpty || $0.note.localizedCaseInsensitiveContains(search)) }) { record in
                DisclosureGroup(String(record.note.prefix(80))) {
                    Text(verbatim: record.note).textSelection(.enabled)
                    Text(record.created.formatted()).font(.caption)
                    Button(restoreLabel) {
                        let lines = record.note.split(separator: "\n", maxSplits: 1, omittingEmptySubsequences: false)
                        restore(String(lines.first ?? ""), lines.count > 1 ? String(lines[1]) : "")
                    }
                    Menu("Move to folder") {
                        ForEach(kinds.filter { $0 != kind }, id: \.self) { folder in
                            Button(folder) {
                                let original = record.category
                                record.category = folder
                                do { try db.save(); status = "Moved to " + folder }
                                catch { record.category = original; status = error.localizedDescription }
                            }
                        }
                    }
                    Button("Delete local copy", role: .destructive) { deletion = record }
                }
            }
        }
        .confirmationDialog("Delete this copy from Daily log?", isPresented: Binding(get: { deletion != nil }, set: { if !$0 { deletion = nil } }), titleVisibility: .visible, presenting: deletion) { record in
            Button("Delete", role: .destructive) {
                let store = ModelContext(db.container)
                guard let item = store.model(for: record.persistentModelID) as? DailyRecord else { return }
                store.delete(item)
                do { try store.save(); status = "Deleted local copy." }
                catch { status = error.localizedDescription }
            }
        }
    }

    private func save() {
        let content = subject.components(separatedBy: .newlines).joined(separator: " ") + "\n" + message
        guard content.utf8.count <= 60_000 else { status = "Keep saved text under 60 KB."; return }
        guard !rows.contains(where: { $0.category == kind && $0.note == content }) else { status = "Already saved in this folder."; return }
        let store = ModelContext(db.container)
        store.insert(DailyRecord(kind, content, 0))
        do { try store.save(); status = "Saved to " + kind }
        catch { status = error.localizedDescription }
    }
}
