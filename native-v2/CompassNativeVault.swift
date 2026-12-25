import SwiftUI
import CryptoKit
import Security
import LocalAuthentication
import NaturalLanguage

// Separate device-only native notes. This does not decrypt the web vault.
struct CompassPrivateNote: Codable, Identifiable {
    let id: UUID
    let created: Date
    var updated: Date
    var text: String
    var category: String
    var expiresAt: Date?
    var revisionHistory: [String]

    init(id: UUID, created: Date, text: String, category: String = "General",
         expiresAt: Date? = nil, updated: Date? = nil, revisionHistory: [String] = []) {
        self.id = id
        self.created = created
        self.updated = updated ?? created
        self.text = text
        self.category = category
        self.expiresAt = expiresAt
        self.revisionHistory = Array(revisionHistory.suffix(10))
    }

    private enum CodingKeys: String, CodingKey {
        case id, created, updated, text, category, expiresAt, revisionHistory
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        id = try values.decode(UUID.self, forKey: .id)
        created = try values.decode(Date.self, forKey: .created)
        text = try values.decode(String.self, forKey: .text)
        updated = try values.decodeIfPresent(Date.self, forKey: .updated) ?? created
        category = try values.decodeIfPresent(String.self, forKey: .category) ?? "General"
        expiresAt = try values.decodeIfPresent(Date.self, forKey: .expiresAt)
        revisionHistory = Array((try values.decodeIfPresent([String].self, forKey: .revisionHistory) ?? []).suffix(10))
    }
}

@MainActor
final class CompassNativeVault: ObservableObject {
    @Published private(set) var notes: [CompassPrivateNote] = []
    @Published private(set) var unlocked = false
    @Published private(set) var status = "Native notes are locked."
    @Published private(set) var busy = false
    private var key: SymmetricKey?
    private var generation = 0
    private var context: LAContext?
    private let service = "com.compasslifezero.nativev2.vault"
    private let account = "device-only-key-v1"

    private func fileURL() throws -> URL {
        let dir = try FileManager.default.url(for: .applicationSupportDirectory,
            in: .userDomainMask, appropriateFor: nil, create: true)
            .appendingPathComponent("CompassPrivate", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var mutable = dir
        var options = URLResourceValues()
        options.isExcludedFromBackup = true
        try mutable.setResourceValues(options)
        return dir.appendingPathComponent("notes.enc")
    }

    func lock() {
        generation += 1
        context?.invalidate()
        context = nil
        key = nil
        notes = []
        unlocked = false
        busy = false
        status = "Native notes are locked."
    }

    func unlock() async {
        guard !busy && !unlocked else { return }
        busy = true
        let ticket = generation
        defer { if ticket == generation { busy = false } }
        let ctx = LAContext()
        context = ctx
        do {
            guard try await ctx.evaluatePolicy(.deviceOwnerAuthentication,
                localizedReason: "Unlock encrypted Compass notes") else { return }
            guard ticket == generation else { return }
            let file = try fileURL()
            let exists = FileManager.default.fileExists(atPath: file.path)
            let query: [String: Any] = [
                kSecClass as String: kSecClassGenericPassword,
                kSecAttrService as String: service,
                kSecAttrAccount as String: account,
                kSecReturnData as String: true,
                kSecMatchLimit as String: kSecMatchLimitOne,
                kSecUseAuthenticationContext as String: ctx
            ]
            var result: CFTypeRef?
            let found = SecItemCopyMatching(query as CFDictionary, &result)
            let data: Data
            if found == errSecSuccess, let stored = result as? Data, stored.count == 32 {
                data = stored
            } else if found == errSecItemNotFound && !exists {
                let bytes = SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) }
                guard let access = SecAccessControlCreateWithFlags(nil,
                    kSecAttrAccessibleWhenPasscodeSetThisDeviceOnly, .userPresence, nil) else {
                    throw CocoaError(.fileWriteNoPermission)
                }
                let add: [String: Any] = [
                    kSecClass as String: kSecClassGenericPassword,
                    kSecAttrService as String: service,
                    kSecAttrAccount as String: account,
                    kSecAttrAccessControl as String: access,
                    kSecValueData as String: bytes,
                    kSecUseAuthenticationContext as String: ctx
                ]
                guard SecItemAdd(add as CFDictionary, nil) == errSecSuccess else {
                    throw CocoaError(.fileWriteNoPermission)
                }
                data = bytes
            } else {
                throw CocoaError(.fileReadNoPermission)
            }
            guard ticket == generation else { return }
            let candidate = SymmetricKey(data: data)
            let decoded: [CompassPrivateNote]
            if exists {
                let encrypted = try Data(contentsOf: file)
                guard encrypted.count <= 2_000_000 else { throw CocoaError(.fileReadCorruptFile) }
                let clear = try AES.GCM.open(AES.GCM.SealedBox(combined: encrypted), using: candidate)
                decoded = try JSONDecoder().decode([CompassPrivateNote].self, from: clear)
                guard decoded.count <= 200, Set(decoded.map(\.id)).count == decoded.count,
                    decoded.allSatisfy({ !$0.text.isEmpty && $0.text.count <= 4000 }) else {
                    throw CocoaError(.fileReadCorruptFile)
                }
            } else { decoded = [] }
            guard ticket == generation else { return }
            key = candidate
            notes = decoded
            unlocked = true
            status = "Native notes unlocked. Separate from the browser vault."
        } catch {
            if ticket == generation {
                key = nil
                notes = []
                unlocked = false
                status = "Unable to unlock. Existing encrypted data was not changed."
            }
        }
    }

    private func save(_ next: [CompassPrivateNote]) throws {
        guard unlocked, let key, next.count <= 200 else { throw CocoaError(.fileWriteNoPermission) }
        let clear = try JSONEncoder().encode(next)
        guard clear.count <= 1_900_000,
              let encrypted = try AES.GCM.seal(clear, using: key).combined else {
            throw CocoaError(.fileWriteUnknown)
        }
        try encrypted.write(to: fileURL(), options: [.atomic, .completeFileProtection])
        notes = next
    }

    func add(_ text: String, category: String = "General", expiresAt: Date? = nil) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty && clean.count <= 4000 else { status = "Enter 1 to 4000 characters."; return }
        guard !notes.contains(where: { $0.text.localizedCaseInsensitiveCompare(clean) == .orderedSame }) else {
            status = "An identical encrypted note already exists."
            return
        }
        do {
            try save(notes + [CompassPrivateNote(id: UUID(), created: Date(), text: clean, category: category, expiresAt: expiresAt)])
            status = "Encrypted note saved."
        } catch { status = "Note not saved. Existing notes unchanged." }
    }

    func update(_ id: UUID, text: String) {
        let clean = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty && clean.count <= 4000,
              let index = notes.firstIndex(where: { $0.id == id }) else {
            status = "Enter 1 to 4000 characters."
            return
        }
        var next = notes
        next[index].revisionHistory = Array((next[index].revisionHistory + [next[index].text]).suffix(10))
        next[index].text = clean
        next[index].updated = .now
        do {
            try save(next)
            status = "Encrypted note updated."
        } catch { status = "Note not updated. Existing notes unchanged." }
    }

    func remove(_ id: UUID) {
        do {
            try save(notes.filter { $0.id != id })
            status = "Note removed."
        } catch { status = "Unable to remove note." }
    }

    @discardableResult
    func removeExpired(asOf date: Date = .now) -> Int {
        let expired = notes.filter { note in
            guard let expiresAt = note.expiresAt else { return false }
            return expiresAt <= date
        }
        guard !expired.isEmpty else {
            status = "No expired notes to remove."
            return 0
        }
        do {
            try save(notes.filter { note in
                guard let expiresAt = note.expiresAt else { return true }
                return expiresAt > date
            })
            status = "Permanently removed \(expired.count) expired note(s)."
            return expired.count
        } catch {
            status = "Expired notes were not removed. Existing notes unchanged."
            return 0
        }
    }
}

struct CompassNativeNotesView: View {
    @ObservedObject var vault: CompassNativeVault
    @State private var draft = ""
    @State private var removal: UUID?
    @State private var editingNote: CompassPrivateNote?
    @State private var editDraft = ""
    @State private var searchText = ""
    @State private var category = "General"
    @State private var expiry = "Never"
    @State private var historyNote: CompassPrivateNote?
    @State private var showExpired = false
    @State private var confirmExpiredCleanup = false

    private func relevanceScore(for note: CompassPrivateNote, terms: [String], embedding: NLEmbedding?) -> Double {
        let combinedText = note.text + " " + note.category + " " + note.revisionHistory.joined(separator: " ")
        let haystack = combinedText.lowercased()
        let tokenizedTerms = haystack.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        let noteTerms = Set(tokenizedTerms.prefix(100))
        var score = 0.0

        for term in terms {
            let occurrenceCount = haystack.components(separatedBy: term).count - 1
            if haystack == term {
                score += 12
            } else if haystack.contains(term) {
                score += 4
            }
            score += Double(min(max(occurrenceCount - 1, 0), 4))

            guard let embedding, embedding.vector(for: term) != nil else { continue }
            var nearestDistance: Double?
            for candidate in noteTerms where candidate != term {
                guard embedding.vector(for: candidate) != nil else { continue }
                guard let distance = embedding.distance(between: term, and: candidate) else { continue }
                if let currentNearest = nearestDistance {
                    if distance < currentNearest {
                        nearestDistance = distance
                    }
                } else {
                    nearestDistance = distance
                }
            }
            if let nearestDistance, nearestDistance < 1.0 {
                score += max(0, 2.0 - nearestDistance)
            }
        }
        return score
    }

    private var filteredNotes: [CompassPrivateNote] {
        let now = Date.now
        let visible = vault.notes.filter { note in
            showExpired || note.expiresAt == nil || note.expiresAt! > now
        }
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return visible.sorted { $0.updated > $1.updated } }
        let terms = query.lowercased().split(whereSeparator: { !$0.isLetter && !$0.isNumber }).map(String.init)
        guard !terms.isEmpty else { return visible.sorted { $0.updated > $1.updated } }

        let embedding = NLEmbedding.wordEmbedding(for: .english)
        let ranked: [(note: CompassPrivateNote, score: Double)] = visible.map { note in
            (note: note, score: relevanceScore(for: note, terms: terms, embedding: embedding))
        }
        return ranked
            .filter { $0.score > 0 }
            .sorted { lhs, rhs in
                lhs.score == rhs.score ? lhs.note.updated > rhs.note.updated : lhs.score > rhs.score
            }
            .map { $0.note }
    }

    private var expiredCount: Int {
        vault.notes.filter { ($0.expiresAt ?? .distantFuture) <= .now }.count
    }
    var body: some View {
        Section("Native encrypted notes") {
            Text(vault.status).foregroundStyle(.secondary)
            if vault.unlocked {
                TextField("Search private notes", text: $searchText)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Text("Showing \(filteredNotes.count) of \(vault.notes.count) notes").font(.caption).foregroundStyle(.secondary)
                Toggle("Show expired notes", isOn: $showExpired)
                if expiredCount > 0 {
                    Button("Permanently remove \(expiredCount) expired notes", role: .destructive) {
                        confirmExpiredCleanup = true
                    }
                }
                TextField("Private note", text: $draft, axis: .vertical).lineLimit(3...6)
                Picker("Category", selection: $category) {
                    ForEach(["General", "Personal", "Work", "Health", "Ideas", "Reference"], id: \.self) { Text($0) }
                }
                Picker("Expiration", selection: $expiry) {
                    ForEach(["Never", "30 days", "90 days", "1 year"], id: \.self) { Text($0) }
                }
                Button("Save encrypted note") {
                    let previous = vault.notes.count
                    let days = expiry == "30 days" ? 30 : (expiry == "90 days" ? 90 : (expiry == "1 year" ? 365 : 0))
                    let expiration = days > 0 ? Calendar.current.date(byAdding: .day, value: days, to: .now) : nil
                    vault.add(draft, category: category, expiresAt: expiration)
                    if vault.notes.count > previous { draft = "" }
                }
                ForEach(filteredNotes) { note in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(note.text).textSelection(.enabled)
                        HStack {
                            Text(note.category)
                            if let expiresAt = note.expiresAt {
                                Text(expiresAt <= .now ? "Expired" : "Expires " + expiresAt.formatted(date: .abbreviated, time: .omitted))
                                    .foregroundStyle(expiresAt <= .now ? .red : .secondary)
                            }
                            Text("Revisions: \(note.revisionHistory.count)")
                        }.font(.caption).foregroundStyle(.secondary)
                        Text("Created " + note.created.formatted(date: .abbreviated, time: .omitted) + " · Updated " + note.updated.formatted(date: .abbreviated, time: .omitted))
                            .font(.caption2).foregroundStyle(.tertiary)
                        HStack {
                            Button("Edit") {
                                editingNote = note
                                editDraft = note.text
                            }
                            .buttonStyle(.bordered)
                            if !note.revisionHistory.isEmpty {
                                Button("History") { historyNote = note }
                                    .buttonStyle(.bordered)
                            }
                            Button("Remove", role: .destructive) { removal = note.id }
                                .buttonStyle(.bordered)
                        }
                    }
                }
                Button("Lock native notes") { draft = ""; searchText = ""; vault.lock() }
            } else {
                Button("Unlock encrypted notes") { Task { await vault.unlock() } }.disabled(vault.busy)
            }
            Text("Device-only encryption. The key requires Face ID or device passcode and is not backed up. Loss of the device or passcode-protected key means loss of these notes. No sync or account recovery for native notes yet.").font(.caption)
        }
        .sheet(item: $editingNote) { note in
            NavigationStack {
                Form {
                    Section("Edit encrypted note") {
                        TextEditor(text: $editDraft).frame(minHeight: 180)
                        Text("\(editDraft.count) of 4000 characters")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .navigationTitle("Edit note")
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Cancel") { editingNote = nil; editDraft = "" }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            vault.update(note.id, text: editDraft)
                            editingNote = nil
                            editDraft = ""
                        }
                        .disabled(editDraft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || editDraft.count > 4000)
                    }
                }
            }
        }
        .sheet(item: $historyNote) { note in
            NavigationStack {
                List {
                    Section("Previous versions") {
                        ForEach(Array(note.revisionHistory.enumerated()), id: \.offset) { index, version in
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Version \(index + 1)").font(.caption.weight(.semibold))
                                Text(version).textSelection(.enabled)
                            }
                        }
                    }
                    Section("Current version") {
                        Text(note.text).textSelection(.enabled)
                    }
                }
                .navigationTitle("Note history")
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { historyNote = nil }
                    }
                }
            }
        }
        .confirmationDialog("Remove this encrypted note?", isPresented: Binding(get: { removal != nil }, set: { if !$0 { removal = nil } })) {
            Button("Remove note", role: .destructive) { if let id = removal { vault.remove(id) }; removal = nil }
            Button("Cancel", role: .cancel) { removal = nil }
        }
        .confirmationDialog("Permanently remove expired notes?", isPresented: $confirmExpiredCleanup) {
            Button("Delete expired notes", role: .destructive) { _ = vault.removeExpired(); showExpired = false }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Only notes whose expiration date has passed will be deleted. Active notes remain unchanged.")
        }
        .onChange(of: vault.unlocked) { _, value in
            if !value {
                draft = ""
                editDraft = ""
                searchText = ""
                removal = nil
                editingNote = nil
            }
        }
    }
}


struct CompassNativeVaultScreen: View {
    @StateObject private var vault = CompassNativeVault()
    var body: some View {
        NavigationStack {
            List {
                CompassNativeNotesView(vault: vault)
            }
            .navigationTitle("Private memory")
        }
        .onDisappear { vault.lock() }
    }
}
