import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct ArchiveImport: View {
    @Environment(\.modelContext) private var context
    @State private var picker = false
    @State private var file: Data?
    @State private var passphrase = ""
    @State private var preview: CompassArchive?
    @State private var status = ""
    @State private var busy = false
    @State private var generation = UUID()
    var body: some View {
        Form {
            Section("Encrypted Compass JSON") {
                Text("Verification runs on this phone. Keep the original file for chat, bills, logs and other records outside this import.")
                Button("Choose backup") { picker = true }
                if file != nil {
                    SecureField("Original passphrase",text:$passphrase)
                    Button("Verify on iPhone") { verify() }.disabled(passphrase.isEmpty)
                }
                Text(status)
            }
            if let preview {
                Section("Review before adding") {
                    Text("\(preview.tasks.count) tasks · \(preview.goals.count) goals · \(preview.compass?.memories?.count ?? 0) memories")
                    Text("Existing IDs are skipped. Date-only tasks use 9 AM local time. Goal progress appears in the details. Encrypted sync includes imported records when you run sync.")
                    Button("Add missing records") {
                        do {
                            let count = try preview.insert(into:context.container)
                            status = "Added \(count) records."
                            self.preview = nil
                        } catch { status = "Import failed. Check the backup format." }
                    }
                    Button("Discard preview",role:.cancel) { self.preview = nil }
                }
            }
        }.disabled(busy).navigationTitle("Import backup")
        .onDisappear { generation = UUID(); passphrase = ""; file = nil; preview = nil }
        .fileImporter(isPresented:$picker,allowedContentTypes:[.json]) { result in
            file = nil
            preview = nil
            passphrase = ""
            do {
                let url = try result.get()
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let handle = try FileHandle(forReadingFrom:url)
                defer { try? handle.close() }
                guard let data = try handle.read(upToCount:4_500_001), data.count <= 4_500_000 else { throw CocoaError(.fileReadTooLarge) }
                file = data
                status = "Ready to verify."
            } catch { status = "Choose a Compass JSON backup up to 4.5 MB." }
        }
    }
    private func verify() {
        guard let file, !busy else { return }
        let password = passphrase
        let token = generation
        passphrase = ""
        busy = true
        status = "Verifying…"
        Task {
            defer { busy = false }
            do {
                let archive = try await Task.detached { try CompassArchive.open(file,password:password) }.value
                guard generation == token else { return }
                self.file = nil
                preview = archive
                status = "Verified. No changes yet."
            } catch { status = "Check the passphrase and backup format." }
        }
    }
}
