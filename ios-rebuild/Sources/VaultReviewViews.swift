import SwiftUI
import SwiftData

// Foreground retry is separate from explicitly enabled iOS background refresh.
struct VaultForegroundRetry: ViewModifier {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var phase
    @EnvironmentObject private var backend: CompassBackend

    @AppStorage("compass.sync.onSave") private var onSave = false
    @AppStorage("recovery.pause.synchronization") private var paused = false
    @State private var debounce:Task<Void,Never>?
    @State private var previous:Date?
    func body(content: Content) -> some View {
        content
            .onChange(of:paused) { _,_ in update(phase == .active) }
            .task(id: phase == .active && !paused) {
                guard phase == .active else { return }
                while !Task.isCancelled && Stability.Service.synchronization.enabled {
                    do { try await Task.sleep(for: .seconds(30)) } catch { return }
                    guard phase == .active, Stability.Service.synchronization.enabled else { return }
                    CompassNativeVaultSync.shared.checkWhenDue(context: context, backend: backend)
                }
            }
            .onReceive(NotificationCenter.default.publisher(for:ModelContext.didSave)) { notice in
                guard let saved = notice.object as? ModelContext, saved.container === context.container else { return }
                guard Stability.Service.synchronization.enabled, onSave, phase == .active else { return }
                let sync = CompassNativeVaultSync.shared
                guard !sync.syncing, sync.autoMinutes > 0, sync.review == nil else { return }
                debounce?.cancel()
                let wait = max(12,60 + (previous?.timeIntervalSinceNow ?? -60))
                debounce = Task { @MainActor in
                    do { try await Task.sleep(for:.seconds(wait)) } catch { return }
                    guard ReliabilityPolicy.maySend(enabled:onSave,active:phase == .active,interval:sync.autoMinutes,
                        syncing:sync.syncing,queued:sync.queued,conflict:sync.review != nil,previous:previous,now:.now),
                          UIApplication.shared.isProtectedDataAvailable else { return }
                    previous = Date()
                    guard Stability.Service.synchronization.enabled else { return }
                    Stability.shared.mark(.sync)
                    sync.start(context:context,backend:backend)
                }
            }
            .onAppear { update(phase == .active) }
            .onChange(of: phase) { _, current in update(current == .active) }
            .onDisappear { update(false) }
            .onChange(of: backend.baseURL) { _, _ in
                update(false)
                update(phase == .active)
            }
    }

    @MainActor private func update(_ requested: Bool) {
        let active = requested && Stability.Service.synchronization.enabled
        if !active { debounce?.cancel(); debounce = nil }
        CompassNativeVaultSync.shared.setForeground(active, context: context, backend: backend)
        if active { CompassNativeVaultSync.shared.checkWhenDue(context: context, backend: backend) }
    }
}

struct VaultDecisions: View {
    let review: VaultReview
    @ObservedObject var sync: CompassNativeVaultSync
    @EnvironmentObject private var backend: CompassBackend
    @Environment(\.modelContext) private var context
    @State private var choices: [String: VaultReview.Choice] = [:]
    @State private var allowRemoval = false
    @State private var confirming = false

    private var removals: Int {
        review.conflicts.filter { row in
            switch choices[row.id] {
            case .phone: return row.phone == nil
            case .cloud: return row.cloud == nil
            case nil: return false
            }
        }.count
    }

    var body: some View {
        Section("Review cloud revision \(review.revision)") {
            Text("Choose the version to keep on both sides. Compass saves encrypted copies of the conflicting records here before applying your choices.")
            if review.conflicts.contains(where: { $0.isDeletion }) {
                Toggle("Allow removing missing records on both sides for this sync", isOn: $allowRemoval)
                Text("Deletion markers travel inside the encrypted vault. Older clients may restore deleted records.").font(.caption)
            }
            ForEach(review.conflicts) { row in
                VStack(alignment: .leading, spacing: 10) {
                    side(row, .phone, "This iPhone", row.phone)
                    Divider()
                    side(row, .cloud, "Cloud", row.cloud)
                }.buttonStyle(.borderless)
            }
            Button("Review and apply \(choices.count) of \(review.conflicts.count)") { confirming = true }
                .disabled(choices.count != review.conflicts.count || (removals > 0 && !allowRemoval))
            Button("Discard choices", role: .cancel) { sync.cancelReview() }
        }
        .confirmationDialog("Apply selected versions on this iPhone and in the cloud? \(removals) records will be removed.",
                            isPresented: $confirming, titleVisibility: .visible) {
            Button("Apply and sync", role: .destructive) {
                sync.start(context: context, backend: backend, choices: choices, allowRemoval: allowRemoval)
            }
        }
    }

    private func side(_ row: VaultConflict, _ choice: VaultReview.Choice, _ source: String, _ item: VaultItem?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(source).font(.caption.bold())
            Text(item?.summary ?? "Record missing").textSelection(.enabled)
            Button {
                choices[row.id] = choice
            } label: {
                Label(item == nil ? "Remove from both" : "Keep this version",
                      systemImage: choices[row.id] == choice ? "checkmark.circle.fill" : "circle")
            }.disabled(item == nil && !allowRemoval)
        }
    }
}

struct VaultCheckpoints: View {
    @ObservedObject var sync: CompassNativeVaultSync
    @Environment(\.modelContext) private var context
    @State private var names = [String]()
    @State private var loaded: VaultDisk.Checkpoint?
    @State private var selected = ""
    @State private var message = ""
    @State private var confirm = false
    @State private var temporaryKey = ""
    @Environment(\.scenePhase) private var phase

    var body: some View {
        CompassList {
            if !names.isEmpty {
                HStack {
                    Label("\(names.count) saved copies",systemImage:"externaldrive")
                    Spacer()
                    if loaded != nil { Label("Opened",systemImage:"lock.open") }
                }.padding().compassCard().privacySensitive()
            }
            Section("On this device") {
                Text("Conflict copies open with the recovery key used at sync time. Restoring creates a separate record with a new ID. Restored daily amounts count toward totals again. Check for an existing copy first. Task dependencies are not duplicated.")
                SecureField("Previous recovery key (optional)",text:$temporaryKey)
                    .textInputAutocapitalization(.never).autocorrectionDisabled()
                    .onChange(of:temporaryKey) { _,_ in names = []; selected = ""; loaded = nil; message = ""; confirm = false }
                Button("Look up conflict copies") { refresh() }
                Text("A previous key opens copies for this session only. It does not change your active sync key.").font(.caption)
                if names.isEmpty { Text("No saved conflicts for this key.") }
                ForEach(names, id: \.self) { name in
                    Button(dateLabel(name)) {
                        selected = name
                        loaded = nil
                        do {
                            loaded = try VaultDisk.recovery(temporaryKey:temporaryKey).read(VaultDisk.Checkpoint.self, name: name)
                            message = ""
                        } catch { message = error.localizedDescription }
                    }
                }
                if !message.isEmpty { Text(message) }
            }
            if let loaded {
                Section("Before cloud revision \(loaded.revision) was reconciled • \(loaded.date.formatted())") {
                    ForEach(loaded.conflicts) { row in
                        if let phone = row.phone { version("iPhone", phone) }
                        if let cloud = row.cloud { version("Cloud", cloud) }
                    }
                    if temporaryKey.isEmpty { Button("Delete encrypted checkpoint", role: .destructive) { confirm = true } }
                }
            }
        }
        .pageIdentity("VaultCheckpoints").navigationTitle("Conflict copies")
        .privacySensitive()
        .onAppear { refresh() }
        .onChange(of:phase) { _,next in if next == .background { clear() } }
        .onDisappear { clear() }
        .confirmationDialog("Permanently remove this local checkpoint?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Delete checkpoint", role: .destructive) {
                do {
                    try VaultDisk.recovery(temporaryKey:temporaryKey).removeCheckpoint(selected)
                    loaded = nil
                    refresh()
                } catch { message = error.localizedDescription }
            }
        }
    }

    private func version(_ source: String, _ item: VaultItem) -> some View {
        VStack(alignment: .leading) {
            Text(source).font(.caption.bold())
            Text(item.summary).textSelection(.enabled)
            Button("Restore as a new copy") {
                do { try item.restoreCopy(to: context.container); message = "Restored a separate copy." }
                catch { message = error.localizedDescription }
            }.disabled(sync.syncing)
        }
    }

    private func clear() {
        temporaryKey = ""; names = []; selected = ""; loaded = nil; message = ""; confirm = false
    }

    private func refresh() {
        do { names = try VaultDisk.recovery(temporaryKey:temporaryKey).checkpoints(); message = "" }
        catch { message = error.localizedDescription }
    }

    private func dateLabel(_ name: String) -> String {
        let parts = name.split(separator: "-")
        guard parts.count >= 2, let seconds = Double(parts[1]) else { return "View saved conflict" }
        return Date(timeIntervalSince1970: seconds).formatted(date: .abbreviated, time: .standard)
    }
}

struct VaultSyncOptions: View {
    @ObservedObject var sync: CompassNativeVaultSync
    @EnvironmentObject private var backend: CompassBackend
    @State private var drafts = false
    @State private var background = false
    @AppStorage("compass.sync.backgroundStatus") private var backgroundStatus = ""
    @AppStorage("routine.refresh.error") private var scheduleError = ""
    @State private var groups = Set<VaultLogGroup>()
    @AppStorage("compass.sync.onSave") private var onSave = false
    @State private var minutes = 0
    @State private var confirm = false
    @State private var status = ""

    var body: some View {
        Section("Sync preferences") {
            Text(backend.baseURL).font(.caption)
            if let date = sync.lastSync {
                Text("Last successful sync \(date.formatted())").font(.caption)
            }
            Picker("While unlocked", selection: $minutes) {
                ForEach(VaultSyncPolicy.intervals, id: \.self) { value in
                    Text(value == 0 ? "Manual" : "Every \(value) minutes").tag(value)
                }
            }
            Group {
                Toggle("Also sync after local saves",isOn:$onSave).disabled(sync.autoMinutes == 0)
                Text("Requires a saved foreground interval. Checks your approved selection after 12 seconds without another save, at most once a minute while unlocked. Automatic changes still stop for conflicts.").font(.caption)
                Toggle("Allow encrypted background sync", isOn:$background)
                Text("iOS may sync your saved selection while Compass is closed and the device is unlocked. Timing is up to iOS, at most once every 15 minutes. No background approvals or deletions.").font(.footnote)
                if background && !scheduleError.isEmpty { Text(scheduleError).font(.caption) }
                if !backgroundStatus.isEmpty { Text(backgroundStatus).font(.caption) }
            }
            Toggle("Include Studio drafts and tags", isOn: $drafts)
            Text("All saved drafts, including private notes.").font(.footnote)
            DisclosureGroup("Daily log groups (\(groups.count) selected)") {
                ForEach(VaultLogGroup.allCases, id: \.self) { group in
                    Toggle(group.categories.joined(separator:", "), isOn: Binding(
                        get: { groups.contains(group) },
                        set: { enabled in
                            if enabled { groups.insert(group) }
                            else { groups.remove(group) }
                        }
                    ))
                }
                Text("Includes existing and future entries with their dates, amounts and notes. Includes CSV imports and recorded bill expenses. Entries linked to external source IDs are excluded. Independent copies may count twice.")
                    .font(.footnote)
            }
            Text("Update all devices before adding drafts or daily logs. Older apps cannot open expanded vaults. Disabling a group leaves cloud copies in place. The encrypted vault has a 1.5 MB limit.")
                .font(.footnote)
            if background != sync.backgroundEnabled || minutes != sync.autoMinutes || drafts != sync.includeDrafts || groups != sync.logGroups {
                Text("Until you apply these changes, manual and scheduled sync use your previous settings.").font(.footnote)
            }
            Button("Apply sync preferences") { confirm = true }
                .disabled(background == sync.backgroundEnabled && minutes == sync.autoMinutes && drafts == sync.includeDrafts && groups == sync.logGroups)
            if !status.isEmpty { Text(status).font(.caption) }
        }
        .disabled(sync.syncing || sync.review != nil || !sync.hasRecoveryKey || !backend.isConfigured)
        .onAppear { load() }
        .onChange(of: sync.backgroundEnabled) { _,_ in load() }
        .onChange(of: sync.autoMinutes) { _,value in if value == 0 { onSave = false }; load() }
        .onChange(of: sync.logGroups) { _,_ in load() }
        .onChange(of: sync.includeDrafts) { _,_ in load() }
        .onChange(of: backend.baseURL) { _,_ in load() }
        .confirmationDialog("Apply these sync preferences?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Apply") {
                do { try sync.configure(minutes:minutes,drafts:drafts,groups:groups,background:background,backend:backend); status = "" }
                catch { status = error.localizedDescription }
            }
        } message: {
            Text("Selected data includes \(selectionSummary). Sync merges new records with \(backend.baseURL). Changes and deletions require review. Background sync is \(background ? "enabled while the device is unlocked, even with Compass locked" : "off").")
        }
    }
    private var selectionSummary: String {
        var names = ["tasks", "goals", "saved memory"]
        if drafts { names.append("drafts and tags") }
        for group in VaultLogGroup.allCases where groups.contains(group) { names.append(contentsOf:group.categories) }
        return names.joined(separator:", ")
    }

    private func load() {
        confirm = false
        background = sync.backgroundEnabled
        groups = sync.logGroups
        minutes = sync.autoMinutes
        drafts = sync.includeDrafts
    }
}
