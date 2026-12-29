import SwiftUI
import SwiftData
import UIKit

struct NativeMemoryScreen: View {
    @Query(sort: \CompassMemory.updatedAt, order: .reverse) private var memories: [CompassMemory]
    @Environment(\.modelContext) private var modelContext
    @State private var removing:UUID?
    @State private var showingAdd = false

    @State private var search = ""
    @State private var editing: CompassMemory?
    @State private var message = ""
    @AppStorage("compass.preferences.capture") private var capture = false
    private var results: [CompassMemory] {
        memories.filter { search.isEmpty || ($0.title + " " + $0.content).localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        CompassList {
            Toggle("Save preference statements",isOn:$capture)
            Text("When enabled, Friday stores short statements beginning with I prefer or I like on this device. These notes are included in memory backups.").font(.caption)
            NavigationLink("Organize and review preferences") { MemoryLearning() }
            NavigationLink("Search related ideas") { LocalSemanticSearch() }
            NavigationLink("Manage AI memory access") { MemoryAccess() }
            if !results.isEmpty {
                MemoryMap(items: results) { editing = $0 }
                    .listRowBackground(Color.clear)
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
                    Text(memory.title).font(.headline).fridayLens()
                    Text(memory.content).font(.subheadline).foregroundStyle(.secondary)
                    Text("Updated " + memory.updatedAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2).foregroundStyle(.tertiary)
                }
                .padding(.vertical, 4)
                .swipeActions(edge: .leading) {
                    Button("Edit") { editing = memory }.tint(.blue)
                }
                .swipeActions(edge:.trailing,allowsFullSwipe:false) {
                    Button("Delete",role:.destructive) { removing = memory.id }
                }
            }
        }
        .confirmationDialog("Delete this memory and revoke Friday’s access?",isPresented:Binding(get:{ removing != nil },set:{ if !$0 { removing = nil } }),titleVisibility:.visible,presenting:removing) { id in
            Button("Delete memory",role:.destructive) {
                do {
                    let transaction = ModelContext(modelContext.container)
                    let rows = try transaction.fetch(FetchDescriptor<CompassMemory>(predicate:#Predicate { $0.id == id }))
                    guard rows.count == 1,let row = rows.first else { message = "The memory changed. Refresh before deleting."; return }
                    try VaultDisk.invalidateGrants([id])
                    transaction.delete(row)
                    try transaction.save()
                    message = ""
                } catch { message = error.localizedDescription }
            }
        }
        .scrollContentBackground(.hidden)
        .background { CompassSky() }
        .pageIdentity("NativeMemoryScreen").navigationTitle("Memory")
        .searchable(text: $search)
        .orbitSheet(item: $editing) { AddNativeMemorySheet(original: $0) }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showingAdd = true } label: { Image(systemName: "plus") }
            }
        }
        .orbitSheet(isPresented: $showingAdd) { AddNativeMemorySheet() }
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
    @State private var started = false
    @State private var revision:Date?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:16) {
                    Label("Memory",systemImage:"bookmark").foregroundStyle(.secondary)
                    if prompt.isEmpty { TextField("Memory title", text: $title).guideField("Memory title",empty:title.isEmpty).font(.title2.bold()) }
                    else { Text(prompt).font(.headline) }
                    if !message.isEmpty { Text(message).foregroundStyle(.red) }
                    Text("What should Compass remember?").font(.subheadline)
                    TextEditor(text:$content).frame(minHeight:240).scrollContentBackground(.hidden)
                        .accessibilityLabel("What should Compass remember?").padding(12).compassCard()
                    Text("\(content.count) characters").font(.caption).monospacedDigit()
                }.padding()
            }.scrollDismissesKeyboard(.interactively).background { CompassSky() }
            .onAppear {
                guard !started else { return }; started = true
                revision = original?.updatedAt
                title = original?.title ?? prompt
                content = original?.content ?? ""
            }
            .modifier(RememberEntry(key:"new-memory",active:original == nil && prompt.isEmpty,value:Binding(get:{
                SavedEntry(name:title,details:content)
            },set:{ entry in title = entry.name; content = entry.details })))
            .pageIdentity("AddNativeMemorySheet").navigationTitle("Save memory")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { title = ""; content = ""; dismiss() } }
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
                                guard original.modelContext != nil,original.updatedAt == revision else { message = "This memory changed. Reopen before saving."; return }
                                try VaultDisk.invalidateGrants([original.id])
                                original.title = cleanTitle
                                original.content = cleanContent
                                original.updatedAt = .now
                            } else {
                                guard prompt.isEmpty || !records.contains(where:{ $0.title == prompt }) else { message = "An answer already exists. Reopen the question to edit it."; return }
                                modelContext.insert(CompassMemory(title: cleanTitle, content: cleanContent))
                            }
                            try modelContext.save()
                            title = ""; content = ""
                            dismiss()
                        } catch { modelContext.rollback(); message = error.localizedDescription }
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }

    }
}

struct NativeVaultSettingsScreen: View {
    @EnvironmentObject private var backend: CompassBackend
    @Environment(\.modelContext) private var modelContext
    @ObservedObject private var sync = CompassNativeVaultSync.shared
    @State private var recoveryKeyInput = ""
    @State private var errorMessage = ""
    @State private var confirmImport = false
    @Environment(\.scenePhase) private var phase
    @State private var checking = false
    @State private var result = ""

    var body: some View {
        CompassForm {
            NavigationLink("Offline backup and recovery") { LocalRecovery() }
            Section("End-to-end encrypted sync") {
                Text(sync.message).font(.caption)
                if sync.hasRecoveryKey {
                    if sync.recoveryKeyForDisplay == nil {
                        Button("Reveal saved recovery key") { sync.revealRecoveryKey() }
                    } else {
                        Button("Hide recovery key") { sync.hideKey() }
                    }
                } else {
                    Button("Create recovery key") {
                        do {
                            _ = try sync.createRecoveryKey()
                            errorMessage = ""
                        } catch { errorMessage = error.localizedDescription }
                    }
                }
                if let key = sync.recoveryKeyForDisplay {
                    Text("Store a secure copy separately. Without this key you cannot open existing encrypted backups.")
                        .font(.footnote).foregroundStyle(.orange)
                    Text(key)
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                    Button("Copy recovery key") { UIPasteboard.general.setItems([["public.utf8-plain-text":key]], options: [.localOnly:true, .expirationDate:Date().addingTimeInterval(60)]) }
                }
                SecureField("Import recovery key", text: $recoveryKeyInput)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .onChange(of: recoveryKeyInput) { _,_ in result = "" }
                Button(checking ? "Checking…" : "Check key against cloud vault without saving") {
                    let input = recoveryKeyInput, url = backend.baseURL
                    checking = true
                    result = ""
                    Task {
                        defer { checking = false }
                        let detail: String
                        do { detail = try await sync.verifyCandidate(input,backend:backend) }
                        catch { detail = error.localizedDescription }
                        if recoveryKeyInput == input && backend.baseURL == url { result = detail }
                    }
                }.disabled(checking || sync.syncing || recoveryKeyInput.isEmpty || !backend.isConfigured)
                if !result.isEmpty { Text(result).font(.caption) }
                Button("Save imported recovery key") {
                    if sync.hasRecoveryKey { confirmImport = true }
                    else { saveImportedKey() }
                }
                .disabled(checking || sync.syncing || recoveryKeyInput.isEmpty)
                Toggle("Retry interrupted sync while unlocked", isOn: Binding(
                    get: { sync.retryEnabled }, set: { sync.setRetry($0) }
                )).disabled(sync.syncing)
                Text("Retries use current records and stop for conflicts. Up to three retries each time the app becomes active. Turn off to clear the queue.")
                    .font(.caption)
                if sync.queued && !sync.syncing {
                    Label("Retry pending for the original connection and key", systemImage: "clock")
                }
                if sync.syncing {
                    ProgressView("Syncing…")
                } else if sync.review == nil {
                    Button("Sync saved selection now") {
                        errorMessage = ""
                        sync.start(context: modelContext, backend: backend)
                    }.disabled(!backend.isConfigured || !sync.hasRecoveryKey)
                }
                NavigationLink("Recover previous conflict versions") {
                    VaultCheckpoints(sync: sync)
                }.disabled(!sync.hasRecoveryKey)
            }
            VaultSyncOptions(sync:sync)
            if let review = sync.review {
                VaultDecisions(review: review, sync: sync)
            }
            Section("What sync does") {
                Text("Tasks, goals, saved memories and any enabled groups are encrypted on this iPhone. New IDs merge automatically. Different versions of an existing ID require review. Deletions are offered only for previously synced records or cloud deletion markers.")
                Text("Bills, habits, plans and routines stay local. Use Offline backup to transfer these. Conflict copies stay on this device and open offline with the same recovery key.")
            }.font(.footnote)
            if !errorMessage.isEmpty {
                Section("Status") { Text(errorMessage).font(.caption).foregroundStyle(.red) }
            }
        }
        .scrollContentBackground(.hidden)
        .background { CompassSky() }
        .pageIdentity("NativeVaultSettingsScreen").navigationTitle("Encrypted sync")
        .onDisappear { sync.hideKey(); recoveryKeyInput = "" }
        .onChange(of: phase) { _,value in
            if value == .background { sync.hideKey(); recoveryKeyInput = ""; confirmImport = false }
        }
        .onChange(of: backend.baseURL) { _,_ in result = "" }
        .confirmationDialog("Replace the recovery key stored on this iPhone?", isPresented: $confirmImport, titleVisibility: .visible) {
            Button("Replace saved key", role: .destructive) { saveImportedKey() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Save the current key separately first. Replacing the key disables access to older backups and conflict copies until you reimport it. Pending sync retries will be cleared.")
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
