import SwiftUI
import SwiftData
import LocalAuthentication
import CryptoKit

private struct SecuritySession: Decodable {
    let session, expires: String
}

private struct SecuritySummary: Decodable {
    struct Event: Decodable, Identifiable {
        let id, at, group: String
        let status: Int
    }
    let active, revision, bankLinks, creditRows, subscriptions, pushJobs, researchJobs, agentJobs: Int
    let updated: String?
    let events: [Event]
    var export: String {
        let rows = events.map { $0.at + " • " + $0.group + " • HTTP " + String($0.status) }
        return (["Compass owner API • recent process events", "Time (UTC) • Group • Response"] + rows).joined(separator:"\n")
    }
}

struct AccountSecurity: View {
    @EnvironmentObject private var backend: CompassBackend
    @Environment(\.scenePhase) private var phase
    @State private var session: SecuritySession?
    @State private var summary: SecuritySummary?
    @State private var message = ""
    @State private var busy = false
    @State private var confirm = false
    @State private var failures = false
    @State private var generation = UUID()

    var body: some View {
        CompassList {
            NavigationLink {
                LiveAccess()
            } label: {
                Label("Check connected accounts",systemImage:"checkmark.shield")
            }
            NavigationLink("Local privacy and storage") { LocalPrivacyDesk() }
            NavigationLink("Offline backup and recovery") { LocalRecovery() }
            Section("Owner account") {
                Text(URL(string: backend.baseURL)?.host ?? "No server connected")
                NavigationLink("Connection and sign out") { NativeBackendSettingsScreen() }
                if session == nil {
                    Button("Authenticate for security review") { Task { await open() } }
                        .disabled(!backend.isConfigured || busy)
                } else {
                    Text("Review expires at " + (session?.expires ?? "") + " UTC")
                    Button("Refresh review") { Task { await refresh() } }.disabled(busy)
                    Button("End this review") { close() }
                    Button("End all security reviews",role:.destructive) { confirm = true }
                }
                Text("A review lasts three minutes. Ending one keeps the owner token active. To revoke a compromised owner token, rotate it on the private server and reconnect authorized devices.").font(.caption)
                if busy { ProgressView() }
                if !message.isEmpty { Text(message).textSelection(.enabled) }
            }
            if let info = summary {
                Section("Private backend inventory") {
                    LabeledContent("Security reviews",value:String(info.active))
                    LabeledContent("Linked bank items",value:String(info.bankLinks))
                    LabeledContent("Credit records",value:String(info.creditRows))
                    LabeledContent("Push subscriptions",value:String(info.subscriptions))
                    LabeledContent("Pending push jobs",value:String(info.pushJobs))
                    LabeledContent("Pending research jobs",value:String(info.researchJobs))
                    LabeledContent("Pending agent jobs",value:String(info.agentJobs))
                    LabeledContent("Native vault revision",value:String(info.revision))
                    if let updated = info.updated { Text("Last upload " + updated) }
                    Button("Verify key against cloud copy") { Task { await verify() } }
                        .disabled(busy || info.revision == 0)
                    Text("Verification opens the encrypted snapshot on this device. No local or cloud records are changed.").font(.caption)
                }
                Section("Recent API activity") {
                    let denied = info.events.filter { $0.status == 401 }.count
                    Text("\(denied) unauthorized responses in \(info.events.count) recent requests")
                    Text("Up to 100 events since this server process started. No API payloads, IP addresses, keys or raw paths. Public routes and early request rejections are excluded.").font(.caption)
                    Toggle("Errors only",isOn:$failures)
                    ShareLink(item:info.export) { Label("Share all event metadata",systemImage:"square.and.arrow.up") }
                    ForEach(info.events.filter { !failures || $0.status >= 400 }) { event in
                        LabeledContent(event.group.capitalized + " • HTTP " + String(event.status), value:event.at).font(.caption)
                    }
                }
            }
        }
        .pageIdentity("AccountSecurity").navigationTitle("Account security")
        .task(id: session?.session) {
            guard session != nil else { return }
            do { try await Task.sleep(for:.seconds(180)) } catch { return }
            close()
        }
        .onDisappear { close() }
        .onChange(of:phase) { _, state in
            if state == .background || (state == .inactive && session != nil) { close() }
        }
        .onChange(of:backend.baseURL) { _, _ in clear() }
        .confirmationDialog("End all open security reviews on this server process?",isPresented:$confirm,titleVisibility:.visible) {
            Button("End all reviews",role:.destructive) { close(all:true) }
        }
    }

    private func clear() {
        generation = UUID()
        session = nil
        summary = nil
        message = ""
        busy = false
    }

    private func open() async {
        guard !busy else { return }
        let current = generation
        busy = true
        defer { if generation == current { busy = false } }
        do {
            let approved = try await LAContext().evaluatePolicy(.deviceOwnerAuthentication,
                localizedReason:"Review private server activity and verify backup access")
            guard approved, current == generation else { return }
            let grant: SecuritySession = try await backend.post("/security/start")
            guard current == generation else { return }
            session = grant
            await refresh()
        } catch { if current == generation { message = error.localizedDescription } }
    }

    private func refresh() async {
        guard let grant = session else { return }
        busy = true
        defer { if session?.session == grant.session { busy = false } }
        do {
            let info: SecuritySummary = try await backend.post("/security/review",body:["session":grant.session])
            guard session?.session == grant.session else { return }
            summary = info
            message = ""
        } catch {
            if session?.session == grant.session { clear(); message = error.localizedDescription }
        }
    }

    private func close(all: Bool = false) {
        let grant = session
        let origin = backend.baseURL
        clear()
        let current = generation
        guard let grant else { return }
        Task {
            struct Receipt: Decodable { let closed: Bool }
            guard origin == backend.baseURL else { return }
            do {
                let reply: Receipt = try await backend.post(all ? "/security/revoke-all" : "/security/close",
                    body:["session":grant.session,"confirm":all ? "END ALL SECURITY REVIEWS" : ""])
                if current == generation { message = reply.closed ? "Server confirmed closure." : "Closure unconfirmed." }
            } catch {
                if current == generation { message = "Local review closed. Server confirmation unavailable. Reviews expire automatically." }
            }
        }
    }

    private func verify() async {
        struct Vault: Decodable {
            struct Envelope: Decodable { let version: Int; let combined: String }
            let revision: Int
            let envelope: Envelope?
        }
        let current = generation
        busy = true
        defer { if generation == current { busy = false } }
        do {
            guard let grant = session else { return }
            let remote: Vault = try await backend.post("/security/vault",body:["session":grant.session])
            guard current == generation else { return }
            guard let box = remote.envelope, box.version == 1, box.combined.utf8.count <= 2_000_000,
                  let data = Data(base64Encoded:box.combined) else { throw VaultProblem("No readable native vault.") }
            let plain = try AES.GCM.open(AES.GCM.SealedBox(combined:data),using:VaultDisk.recovery().key,
                                         authenticating:Data("Compass native vault v1".utf8))
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let snapshot = try decoder.decode(NativeVaultSnapshot.self,from:plain)
            let count = try snapshot.items().count
            message = "Authenticated revision \(remote.revision) with \(count) records. Store a separate recovery key copy."
        } catch { if generation == current { message = "Verification failed. " + error.localizedDescription } }
    }
}

private struct LocalPrivacyDesk: View {
    @Environment(\.modelContext) private var db
    @Query(sort:\DailyRecord.created) private var records:[DailyRecord]
    @AppStorage("friday.grants.v1") private var grants = Data()
    @AppStorage("compass.assistant.forceLocal") private var local = false
    @AppStorage("friday.archive") private var archive = false
    @AppStorage("compass.friday.repeat") private var handsFree = false
    @State private var category = "Chat archive"
    @State private var cutoff = Calendar.current.date(byAdding:.day,value:-30,to:Date()) ?? Date()
    @State private var preview = [DailyRecord]()
    @State private var confirm = false
    @State private var message = ""
    private let kinds = ["Chat archive","Mission report","Evidence note","Draft"]
    private var matching: [DailyRecord] {
        records.filter { $0.category == category && $0.created < cutoff }
    }

    var body: some View {
        CompassForm("LocalPrivacyDesk",["Friday on this device", "Review local retention"]) {
            VStack(alignment:.leading,spacing:8) {
                Label(local ? "Local commands" : "Connected commands allowed",systemImage:local ? "iphone" : "network")
                Label(archive ? "Archive on" : "Archive off",systemImage:archive ? "archivebox" : "lock")
                Label(handsFree ? "Continue listening" : "Single reply",systemImage:handsFree ? "mic" : "mic.slash")
            }.padding().compassCard()
            Section("Friday on this device") {
                Toggle("Use local commands only",isOn:$local)
                Toggle("Archive new messages",isOn:$archive)
                Toggle("Continue listening after replies",isOn:$handsFree)
                Text("\(MemoryAllowance.list(grants).count) unexpired AI memory permissions")
                Button("Revoke all AI memory permissions",role:.destructive) { grants = Data() }
                Text("These changes affect future requests. Use Manage AI memory access to grant individual notes again.").font(.caption)
            }.id("Friday on this device")
            Section("Review local retention") {
                Picker("Record type",selection:$category) {
                    ForEach(kinds,id:\.self) { Text($0) }
                }
                DatePicker("Created before",selection:$cutoff,in:...Date.now)
                let matches = matching
                let bytes = matches.reduce(0) { $0 + $1.note.utf8.count }
                Text("\(matches.count) records • \(bytes) bytes of text")
                DisclosureGroup("Inspect matches") {
                    ForEach(matches) { row in
                        Text(row.created.formatted() + " • " + String(row.note.prefix(100)))
                    }
                }
                Text("Applies once to local records only, including drafts edited after creation. Previously exported copies and server data remain.").font(.caption)
                NavigationLink("Save an encrypted backup first") { LocalRecovery() }
                Button("Review deletion",role:.destructive) {
                    preview = matches
                    confirm = true
                }.disabled(matches.isEmpty)
                if !message.isEmpty { Text(message) }
            }.id("Review local retention")
        }
        .pageIdentity("LocalPrivacyDesk").navigationTitle("Local privacy")
        .confirmationDialog("Permanently delete \(preview.count) local records from \(category)?",
                            isPresented:$confirm,titleVisibility:.visible) {
            Button("Authenticate and delete",role:.destructive) { Task { await remove() } }
        }
    }

    private func remove() async {
        let chosen = preview
        let ids = Set(chosen.map(\.persistentModelID))
        let text = chosen.map(\.note)
        defer { preview = [] }
        do {
            guard try await LAContext().evaluatePolicy(.deviceOwnerAuthentication,
                localizedReason:"Delete reviewed local Compass records") else { return }
            guard !chosen.isEmpty, Set(matching.map(\.persistentModelID)) == ids,
                  chosen.map(\.note) == text else { message = "Records changed. Review again."; return }
            try db.save()
            let transaction = ModelContext(db.container)
            transaction.autosaveEnabled = false
            let rows = try transaction.fetch(FetchDescriptor<DailyRecord>()).filter { ids.contains($0.persistentModelID) }
            guard rows.count == ids.count else { message = "Selection changed. Review again."; return }
            for row in rows { transaction.delete(row) }
            try transaction.save()
            message = "Deleted \(rows.count) local records."
        } catch { message = error.localizedDescription }
    }
}
