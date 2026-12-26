import SwiftUI
import SwiftData
import UIKit

struct NativeMemoryScreen: View {
    @Query(sort: \CompassMemory.updatedAt, order: .reverse) private var memories: [CompassMemory]
    @Environment(\.modelContext) private var modelContext
    @State private var showingAdd = false

    @State private var search = ""
    @State private var editing: CompassMemory?
    @State private var message = ""
    private var results: [CompassMemory] {
        memories.filter { search.isEmpty || ($0.title + " " + $0.content).localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        List {
            if !results.isEmpty {
                MemoryMap(items: results) { editing = $0 }
                    .listRowBackground(Color.black)
            }
            if memories.count > 1 {
                NavigationLink { MemoryReview() } label: {
                    Label("Review duplicates and conflicts", systemImage: "rectangle.on.rectangle")
                }
            }
            if memories.isEmpty {
                ContentUnavailableView("No saved memory", systemImage: "brain", description: Text("Add details Compass should retain on this device."))
            }
            if !message.isEmpty { Text(message).foregroundStyle(.red) }
            ForEach(results) { memory in
                VStack(alignment: .leading, spacing: 5) {
                    Text(memory.title).font(.headline)
                    Text(memory.content).font(.subheadline).foregroundStyle(.secondary)
                    Text("Updated " + memory.updatedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2).foregroundStyle(.tertiary)
                }
                .padding(.vertical, 4)
                .swipeActions(edge: .leading) {
                    Button("Edit") { editing = memory }.tint(.blue)
                }
            }
            .onDelete { offsets in
                let snapshot = results
                for index in offsets { modelContext.delete(snapshot[index]) }
                do { try modelContext.save(); message = "" }
                catch { modelContext.rollback(); message = error.localizedDescription }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.black)
        .navigationTitle("Memory")
        .searchable(text: $search)
        .sheet(item: $editing) { AddNativeMemorySheet(original: $0) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .sheet(isPresented: $showingAdd) { AddNativeMemorySheet() }
    }
}

struct AddNativeMemorySheet: View {
    var original: CompassMemory? = nil
    var prompt = ""
    @State private var message = ""
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var content = ""

    var body: some View {
        NavigationStack {
            Form {
                if prompt.isEmpty { TextField("Memory title", text: $title) }
                else { Text(prompt) }
                if !message.isEmpty { Text(message).foregroundStyle(.red) }
                TextField("What should Compass remember?", text: $content, axis: .vertical)
                    .lineLimit(3...8)
            }
            .onAppear {
                title = original?.title ?? prompt
                content = original?.content ?? ""
            }
            .navigationTitle("Save memory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
                        let cleanContent = content.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !cleanTitle.isEmpty, !cleanContent.isEmpty else { return }
                        do {
                            let records = try modelContext.fetch(FetchDescriptor<CompassMemory>())
                            if records.contains(where: { $0.id != original?.id &&
                                $0.title.localizedCaseInsensitiveCompare(cleanTitle) == .orderedSame &&
                                $0.content.localizedCaseInsensitiveCompare(cleanContent) == .orderedSame }) {
                                message = "That memory already exists."
                                return
                            }
                            if let original {
                                original.title = cleanTitle
                                original.content = cleanContent
                                original.updatedAt = .now
                            } else {
                                modelContext.insert(CompassMemory(title: cleanTitle, content: cleanContent))
                            }
                            try modelContext.save()
                            dismiss()
                        } catch { modelContext.rollback(); message = error.localizedDescription }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

struct NativeVaultSettingsScreen: View {
    @EnvironmentObject private var backend: CompassBackend
    @Environment(\.modelContext) private var modelContext
    @StateObject private var sync = CompassNativeVaultSync()
    @State private var recoveryKeyInput = ""
    @State private var errorMessage = ""
    @State private var confirmImport = false

    var body: some View {
        Form {
            NavigationLink("Offline backup and recovery") { LocalRecovery() }
            Section("End-to-end encrypted sync") {
                Text(sync.message).font(.caption)
                if sync.hasRecoveryKey {
                    Button("Reveal saved recovery key") { sync.revealRecoveryKey() }
                } else {
                    Button("Create recovery key") {
                        do {
                            _ = try sync.createRecoveryKey()
                            errorMessage = ""
                        } catch { errorMessage = error.localizedDescription }
                    }
                }
                if let key = sync.recoveryKeyForDisplay {
                    Text("Save this key somewhere safe. It is shown here only after creation.")
                        .font(.footnote).foregroundStyle(.orange)
                    Text(key)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                    Button("Copy recovery key") { UIPasteboard.general.setItems([["public.utf8-plain-text":key]], options: [.localOnly:true, .expirationDate:Date().addingTimeInterval(60)]) }
                }
                TextField("Import recovery key on another device", text: $recoveryKeyInput, axis: .vertical)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save imported recovery key") {
                    if sync.hasRecoveryKey { confirmImport = true }
                    else { saveImportedKey() }
                }
                Button {
                    Task {
                        do {
                            try await sync.sync(context: modelContext, backend: backend)
                            errorMessage = ""
                        } catch { errorMessage = error.localizedDescription }
                    }
                } label: {
                    if sync.syncing { ProgressView() } else { Label("Sync tasks, goals and memory", systemImage: "arrow.triangle.2.circlepath") }
                }
                .disabled(sync.syncing || !backend.isConfigured)
            }
            Section("What sync does") {
                Text("Compass encrypts native tasks, goals and saved memory on this iPhone before sending the snapshot. The backend stores the encrypted envelope. A separate recovery key is required on each device. Sync merges records by ID and last-updated time. It does not delete remote records when a local record is removed.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if !errorMessage.isEmpty {
                Section("Status") { Text(errorMessage).font(.caption).foregroundStyle(.red) }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.black)
        .navigationTitle("Encrypted sync")
        .confirmationDialog("Replace the recovery key stored on this iPhone?", isPresented: $confirmImport, titleVisibility: .visible) {
            Button("Replace saved key", role: .destructive) { saveImportedKey() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only replace the key if you intend to connect this device to a different native cloud vault.")
        }
    }

    private func saveImportedKey() {
        do {
            try sync.importRecoveryKey(recoveryKeyInput)
            recoveryKeyInput = ""
            errorMessage = ""
        } catch { errorMessage = error.localizedDescription }
    }
}
