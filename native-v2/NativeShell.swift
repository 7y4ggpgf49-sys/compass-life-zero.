import SwiftUI
import SwiftData

@main
struct CompassNativeV2App: App {
    var body: some Scene {
        WindowGroup {
            CompassNativeRootView()
                .modelContainer(for: CompassEntry.self)
        }
    }
}

struct CompassModule: Identifiable, Hashable {
    let id: String
    let name: String
    let subtitle: String
    let symbol: String
    let scope: [String]
    let status: String
}

enum CompassModuleCatalog {
    static let all: [CompassModule] = [
        .init(id: "ai", name: "AI", subtitle: "Approved online intelligence", symbol: "sparkles", scope: ["Provider selection and consent", "Conversation and model routing", "Response history and source review"], status: "Native adapter pending"),
        .init(id: "planning", name: "Planning", subtitle: "Tasks, goals and schedules", symbol: "calendar", scope: ["Tasks and priorities", "Goals and milestones", "Daily and weekly plans", "Calendar connections"], status: "Data migration pending"),
        .init(id: "money", name: "Money", subtitle: "Budgets and financial overview", symbol: "chart.line.uptrend.xyaxis", scope: ["Budgets and spending records", "Cash flow and reserves", "Financial snapshots", "Read-only provider connections"], status: "Provider authorization pending"),
        .init(id: "health", name: "Health", subtitle: "Wellness and activity", symbol: "heart", scope: ["Manual wellness logs", "HealthKit permission flow", "Activity summaries", "Local trends"], status: "HealthKit capability and device test pending"),
        .init(id: "studio", name: "Studio", subtitle: "Documents and creative tools", symbol: "square.and.pencil", scope: ["Document workspace", "PDF tools", "Creative projects", "Export and sharing"], status: "Native tools migration pending"),
        .init(id: "system", name: "System", subtitle: "App controls and diagnostics", symbol: "gearshape.2", scope: ["Preferences", "Privacy controls", "Release readiness", "Diagnostics"], status: "Native settings migration pending"),
        .init(id: "chat", name: "Chat", subtitle: "Conversations and voice", symbol: "bubble.left.and.bubble.right", scope: ["Conversation history", "Voice input and output", "Interruption handling", "Bluetooth routing"], status: "Native conversation adapter pending"),
        .init(id: "agents", name: "Agents", subtitle: "Specialists and delegated work", symbol: "person.3", scope: ["Specialist agents", "Delegated missions", "Approval queue", "Execution history"], status: "Backend integration pending"),
        .init(id: "tools", name: "Tools", subtitle: "Utilities and workflows", symbol: "wrench.and.screwdriver", scope: ["Calculators and converters", "Document utilities", "Workflow launchers", "External service actions"], status: "Native tool routing pending"),
        .init(id: "memory", name: "Memory", subtitle: "Private context and corrections", symbol: "brain.head.profile", scope: ["Encrypted memory vault", "Search and retrieval", "Correction history", "Import and recovery"], status: "Vault adapter and migration tests pending"),
        .init(id: "research", name: "Research", subtitle: "Sources and evidence", symbol: "magnifyingglass", scope: ["Research requests", "Source capture", "Evidence review", "Saved reports"], status: "Research service adapter pending"),
        .init(id: "voice", name: "Voice", subtitle: "Hands-free interaction", symbol: "waveform", scope: ["Speech recognition", "Speech synthesis", "Audio session recovery", "Permission-aware foreground sessions"], status: "Native voice integration pending"),
        .init(id: "automation", name: "Automation", subtitle: "Reminders and scheduled work", symbol: "clock.arrow.circlepath", scope: ["Local reminders", "Scheduled workflows", "Notifications", "Background work within iOS limits"], status: "Native scheduling migration pending"),
        .init(id: "communications", name: "Communications", subtitle: "Calendar and connected services", symbol: "envelope", scope: ["Calendar access", "OAuth connections", "Communication drafts", "Explicitly approved external actions"], status: "Account connections pending"),
        .init(id: "cloud", name: "Cloud & Sync", subtitle: "Optional encrypted synchronization", symbol: "icloud", scope: ["Encrypted backup", "Cross-device restore", "Conflict review", "Connection status"], status: "Backend and recovery validation pending"),
        .init(id: "security", name: "Security", subtitle: "Privacy and account protection", symbol: "lock.shield", scope: ["Face ID gate", "Vault authentication", "Credential isolation", "Recovery and audit controls"], status: "Independent security review pending")
    ]
}

struct CompassHomeView: View {
    @AppStorage("compass.native.lastModule") private var lastModule = "ai"
    @State private var search = ""
    @Query private var entries: [CompassEntry]

    private var lastModuleInfo: CompassModule? {
        CompassModuleCatalog.all.first(where: { $0.id == lastModule })
    }

    private var filtered: [CompassModule] {
        guard !search.isEmpty else { return CompassModuleCatalog.all }
        return CompassModuleCatalog.all.filter {
            $0.name.localizedCaseInsensitiveContains(search) ||
            $0.subtitle.localizedCaseInsensitiveContains(search) ||
            $0.scope.contains(where: { $0.localizedCaseInsensitiveContains(search) })
        }
    }

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack {
                        VStack(alignment: .leading, spacing: 5) {
                            Text("COMPASS").font(.caption.weight(.bold)).tracking(4).foregroundStyle(Color(red: 0.84, green: 0.70, blue: 0.42))
                            Text("Your life, organized.").font(.largeTitle.bold())
                        }
                        Spacer()
                        Image(systemName: "location.north.circle.fill")
                            .font(.system(size: 36))
                            .foregroundStyle(Color(red: 0.84, green: 0.70, blue: 0.42))
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Native app foundation", systemImage: "iphone")
                            .font(.headline)
                        Text("This is the new SwiftUI application shell. Existing web features stay intact while each module is migrated and verified.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 18))
                    HStack(spacing: 8) {
                        TextField("Search Compass", text: $search)
                            .textFieldStyle(.roundedBorder)
                            .accessibilityLabel("Search workspaces and capabilities")
                        if !search.isEmpty {
                            Button { search = "" } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundStyle(.secondary)
                            }
                            .accessibilityLabel("Clear workspace search")
                        }
                    }
                    if let recent = lastModuleInfo {
                        NavigationLink(value: recent) {
                            Label {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Continue in \(recent.name)").font(.headline)
                                    Text(recent.subtitle).font(.caption).foregroundStyle(.secondary)
                                }
                            } icon: {
                                Image(systemName: recent.symbol)
                                    .foregroundStyle(Color(red: 0.84, green: 0.70, blue: 0.42))
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(14)
                            .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 14))
                        }
                        .buttonStyle(.plain)
                    }
                    Text("WORKSPACES").font(.caption.weight(.bold)).tracking(2).foregroundStyle(.secondary)
                    if filtered.isEmpty {
                        ContentUnavailableView("No matching workspaces", systemImage: "magnifyingglass",
                            description: Text("Search by workspace name or capability."))
                    }
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(filtered) { module in
                            NavigationLink(value: module) {
                                VStack(alignment: .leading, spacing: 12) {
                                    Image(systemName: module.symbol)
                                        .font(.system(size: 23, weight: .medium))
                                        .foregroundStyle(Color(red: 0.84, green: 0.70, blue: 0.42))
                                    Text(module.name).font(.headline)
                                    Text(module.subtitle).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                                    Text("\(entries.filter { $0.moduleID == module.id }.count) saved records")
                                        .font(.caption2).foregroundStyle(.tertiary)
                                }
                                .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
                                .accessibilityElement(children: .combine)
                                .accessibilityLabel("\(module.name), \(module.subtitle), \(entries.filter { $0.moduleID == module.id }.count) saved records")
                                .padding(14)
                                .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 16))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        Label("Privacy by design", systemImage: "hand.raised")
                            .font(.headline)
                        Text("Compass will ask before sending a request to an online AI provider. This shell does not send data to a provider or store vault contents.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.top, 6)
                }
                .padding(18)
            }
            .background(Color(red: 0.045, green: 0.05, blue: 0.06).ignoresSafeArea())
            .navigationDestination(for: CompassModule.self) { module in
                CompassModuleView(module: module)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink {
                        CompassDataToolsView()
                    } label: {
                        Image(systemName: "externaldrive")
                    }
                    .accessibilityLabel("Data and device tools")
                }
            }
        }
        .tint(Color(red: 0.84, green: 0.70, blue: 0.42))
    }
}

struct CompassModuleView: View {
    let module: CompassModule
    @AppStorage("compass.native.lastModule") private var lastModule = "ai"
    @AppStorage("compass.native.showSensitivePreviews") private var showSensitivePreviews = false
    @AppStorage("compass.native.confirmDestructive") private var confirmDestructive = true
    @State private var pendingDelete: CompassEntry?
    @Environment(\.modelContext) private var modelContext
    @Query private var allEntries: [CompassEntry]
    @State private var showingComposer = false

    private var entries: [CompassEntry] {
        allEntries
            .filter { $0.moduleID == module.id }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    private var isLocalWorkspace: Bool {
        CompassLocalCapabilities.supportsLocalRecords(module.id)
    }

    private var offlineMessage: String {
        switch module.id {
        case "ai":
            return "AI providers need an internet connection. Your saved local records remain available offline."
        case "voice":
            return "Voice features require device speech services and supported audio permissions. This workspace is not an offline voice engine."
        case "cloud":
            return "Cloud backup and cross-device sync require a connection. Local records stay on this iPhone."
        default:
            return "Online integrations are paused while offline. Local records remain available on this iPhone."
        }
    }

    var body: some View {
        List {
            Section {
                Label(module.subtitle, systemImage: module.symbol)
                    .font(.headline)
                Text(isLocalWorkspace ? "Offline workspace. Records save on this iPhone." : offlineMessage)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if module.id == "ai" {
                NavigationLink { CompassAIView() } label: { Label("Open approved AI provider", systemImage: "sparkles") }
                Text("OpenAI-compatible HTTPS provider. API key stored in Keychain. Every prompt requires separate approval.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if module.id == "voice" {
                NavigationLink { CompassVoiceView() } label: { Label("Open foreground voice tools", systemImage: "waveform") }
                Text("Speech capture and spoken playback. Microphone and speech permissions are requested on use.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if module.id == "planning" {
                NavigationLink { CompassPlanningView() } label: { Label("Open task and goal planner", systemImage: "checklist") }
                Text("Manage dated tasks, priorities, goals and completion locally.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if module.id == "money" {
                Section("Recurring bills") {
                    NavigationLink {
                        CompassRecurringBillView()
                    } label: {
                        Label("Manage recurring bills", systemImage: "repeat")
                    }
                }
            }


                NavigationLink { CompassMoneyView() } label: { Label("Open budget and ledger", systemImage: "chart.pie") }
                Text("Track income, expenses and category targets locally. No bank connection.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if module.id == "chat" {
                NavigationLink { CompassChatView() } label: { Label("Open native chat", systemImage: "bubble.left.and.bubble.right") }
                Text("Local chat history with optional provider replies. Each outbound prompt requires explicit approval.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if module.id == "research" {
                NavigationLink { CompassResearchView() } label: { Label("Open saved research library", systemImage: "books.vertical") }
                Text("Save citations and notes locally or capture bounded text from a public HTTPS page. Automated source verification is not included.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if module.id == "agents" {
                NavigationLink { CompassAgentsView() } label: { Label("Open mission board", systemImage: "list.bullet.clipboard") }
                Text("Create and review mission drafts. No background agent execution is claimed.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if module.id == "money" {
                Section("Money data tools") {
                    NavigationLink {
                        CompassMoneyImportView()
                    } label: {
                        Label("Import transactions from CSV", systemImage: "square.and.arrow.down")
                    }
                    NavigationLink {
                        CompassMoneyReportView()
                    } label: {
                        Label("Financial reports and CSV export", systemImage: "chart.bar.doc.horizontal")
                    }
                }
            }

            if module.id == "tools" {
                NavigationLink { CompassToolsView() } label: { Label("Open offline calculators", systemImage: "function") }
            }
            if module.id == "system" {
                NavigationLink { CompassSystemView() } label: { Label("Open system controls", systemImage: "gearshape.2") }
                NavigationLink { CompassNativePreferencesView() } label: { Label("Appearance, startup and privacy", systemImage: "slider.horizontal.3") }
                NavigationLink { CompassSecurityCenterView() } label: { Label("Security and privacy review", systemImage: "lock.shield") }
                NavigationLink { CompassPermissionManagementView() } label: { Label("Device permissions", systemImage: "hand.raised") }
                NavigationLink { CompassPermissionManagementView() } label: { Label("Device permissions", systemImage: "hand.raised") }
            }
            if module.id == "security" {
                NavigationLink { CompassSecurityView() } label: { Label("Open device security checks", systemImage: "lock.shield") }
            }

            if module.id == "communications" {
                Section("Email") {
                    NavigationLink {
                        CompassEmailComposerView()
                    } label: {
                        Label("Create and review email drafts", systemImage: "envelope")
                    }
                }
                Section("Text messages") {
                    NavigationLink {
                        CompassTextMessageComposerView()
                    } label: {
                        Label("Create and review text drafts", systemImage: "message")
                    }
                }
                Section("Contacts") {
                    NavigationLink {
                        CompassContactsView()
                    } label: {
                        Label("Open local contacts", systemImage: "person.crop.circle")
                    }
                    Text("Read names and contact details on this iPhone after you grant permission. Compass does not upload or edit your address book.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Apple Calendar") {
                    NavigationLink {
                        CompassCalendarView()
                    } label: {
                        Label("Open local calendar", systemImage: "calendar")
                    }
                    Text("Read upcoming events and create events in your default Apple Calendar after you tap Save.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            if module.id == "studio" {
                Section("Native Studio") {
                    NavigationLink { CompassStudioView() } label: { Label("Open text and Markdown editor", systemImage: "doc.richtext") }
                    Text("Edit text documents, import UTF-8 text, save local projects and export TXT files.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Document tools") {
                    NavigationLink {
                        CompassPDFToolsView()
                    } label: {
                        Label("Open private PDF reader", systemImage: "doc.text.magnifyingglass")
                    }
                    Text("Extract selectable text or run on-device OCR on scanned PDFs, then export TXT locally. No upload or web view.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            if module.id == "health" {
                Section("Apple Health") {
                    NavigationLink {
                        CompassHealthView()
                    } label: {
                        Label("Open activity dashboard", systemImage: "heart.text.square")
                    }
                    Text("Read-only steps, active energy and exercise totals. iOS asks for permission when you open the dashboard and request data.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if module.id == "memory" {
                Section("Encrypted private memory") {
                    NavigationLink {
                        CompassNativeVaultScreen()
                    } label: {
                        Label("Open encrypted notes vault", systemImage: "lock.shield")
                    }
                    Text("AES-GCM encrypted notes with device authentication and in-vault search while unlocked. The old browser vault is not yet connected.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if isLocalWorkspace {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("LOCAL RECORDS")
                                .font(.caption.weight(.bold))
                                .tracking(1.5)
                                .foregroundStyle(.secondary)
                            Text("\(entries.count) saved")
                                .font(.title2.weight(.semibold))
                        }
                        Spacer()
                        Button {
                            showingComposer = true
                        } label: {
                            Label("Add", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 4)
                }

                Section("Saved in this workspace") {
                    if entries.isEmpty {
                        ContentUnavailableView(
                            "Nothing saved yet",
                            systemImage: module.symbol,
                            description: Text("Add a record. It will be stored locally and remain available without web access.")
                        )
                    } else {
                        ForEach(entries) { entry in
                            VStack(alignment: .leading, spacing: 7) {
                                HStack(alignment: .top) {
                                    if module.id == "planning" || module.id == "automation" {
                                        Button {
                                            entry.isComplete.toggle()
                                            entry.updatedAt = .now
                                        } label: {
                                            Image(systemName: entry.isComplete ? "checkmark.circle.fill" : "circle")
                                                .font(.title3)
                                                .foregroundStyle(entry.isComplete ? .green : .secondary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(entry.title)
                                            .font(.headline)
                                            .strikethrough(entry.isComplete)
                                        if !entry.details.isEmpty {
                                            if showSensitivePreviews {
                                                Text(entry.details)
                                                    .font(.subheadline)
                                                    .foregroundStyle(.secondary)
                                            } else {
                                                Label("Details hidden", systemImage: "eye.slash")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        HStack(spacing: 8) {
                                            Text(entry.category)
                                            if let amount = entry.amount {
                                                Text(amount, format: .currency(code: Locale.current.currency?.identifier ?? "USD"))
                                            }
                                            Text(entry.updatedAt, style: .date)
                                        }
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                            .padding(.vertical, 3)
                            .swipeActions {
                                Button(role: .destructive) {
                                    if confirmDestructive {
                                        pendingDelete = entry
                                    } else {
                                        try? CompassDeletionService.delete([entry], from: modelContext)
                                    }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            } else {
                Section("Offline availability") {
                    Label("Local workspace shell available", systemImage: "checkmark.circle")
                    Label("Online service unavailable without internet", systemImage: "wifi.slash")
                    Text(offlineMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Migration status") {
                Text(module.status)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("This native workspace is being migrated from the existing Compass web implementation. Local records work independently. Connected providers, live AI, sync and remote actions are not represented as offline features.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(module.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { lastModule = module.id }
        .sheet(isPresented: $showingComposer) {
            CompassEntryEditor(module: module)
        }
        .confirmationDialog("Delete this record?", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        ), titleVisibility: .visible) {
            Button("Delete record", role: .destructive) {
                if let pendingDelete { try? CompassDeletionService.delete([pendingDelete], from: modelContext) }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("This removes the selected record from this iPhone.")
        }
    }
}

struct CompassEntryEditor: View {
    let module: CompassModule
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var title = ""
    @State private var details = ""
    @State private var category = "General"
    @State private var amountText = ""

    private var parsedAmount: Double? {
        guard module.id == "money" else { return nil }
        return Double(amountText.replacingOccurrences(of: ",", with: ""))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Record") {
                    TextField("Title", text: $title)
                    TextField("Category", text: $category)
                    if module.id == "money" {
                        TextField("Amount", text: $amountText)
                            .keyboardType(.decimalPad)
                    }
                    VStack(alignment: .leading) {
                        Text("Details")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextEditor(text: $details)
                            .frame(minHeight: 110)
                    }
                }
                Section {
                    Text("Saved on this iPhone. No web connection is needed.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("New \(module.name) record")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let entry = CompassEntry(
                            moduleID: module.id,
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            details: details,
                            category: category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "General" : category,
                            amount: parsedAmount
                        )
                        modelContext.insert(entry)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

                NavigationLink { CompassMoneyView() } label: { Label("Open budget and ledger", systemImage: "chart.pie") }
                Text("Track income, expenses and category targets locally. No bank connection.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if module.id == "chat" {
                NavigationLink { CompassChatView() } label: { Label("Open native chat", systemImage: "bubble.left.and.bubble.right") }
                Text("Local chat history with optional provider replies. Each outbound prompt requires explicit approval.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if module.id == "research" {
                NavigationLink { CompassResearchView() } label: { Label("Open saved research library", systemImage: "books.vertical") }
                Text("Save citations and notes locally or capture bounded text from a public HTTPS page. Automated source verification is not included.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if module.id == "agents" {
                NavigationLink { CompassAgentsView() } label: { Label("Open mission board", systemImage: "list.bullet.clipboard") }
                Text("Create and review mission drafts. No background agent execution is claimed.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            if module.id == "money" {
                Section("Money data tools") {
                    NavigationLink {
                        CompassMoneyImportView()
                    } label: {
                        Label("Import transactions from CSV", systemImage: "square.and.arrow.down")
                    }
                    NavigationLink {
                        CompassMoneyReportView()
                    } label: {
                        Label("Financial reports and CSV export", systemImage: "chart.bar.doc.horizontal")
                    }
                }
            }

            if module.id == "tools" {
                NavigationLink { CompassToolsView() } label: { Label("Open offline calculators", systemImage: "function") }
            }
            if module.id == "system" {
                NavigationLink { CompassSystemView() } label: { Label("Open system controls", systemImage: "gearshape.2") }
                NavigationLink { CompassNativePreferencesView() } label: { Label("Appearance, startup and privacy", systemImage: "slider.horizontal.3") }
                NavigationLink { CompassSecurityCenterView() } label: { Label("Security and privacy review", systemImage: "lock.shield") }

            }
            if module.id == "security" {
                NavigationLink { CompassSecurityView() } label: { Label("Open device security checks", systemImage: "lock.shield") }
            }

            if module.id == "communications" {
                Section("Apple Calendar") {
                    NavigationLink {
                        CompassCalendarView()
                    } label: {
                        Label("Open local calendar", systemImage: "calendar")
                    }
                    Text("Read upcoming events and create events in your default Apple Calendar after you tap Save.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            if module.id == "studio" {
                Section("Native Studio") {
                    NavigationLink { CompassStudioView() } label: { Label("Open text and Markdown editor", systemImage: "doc.richtext") }
                    Text("Edit text documents, import UTF-8 text, save local projects and export TXT files.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section("Document tools") {
                    NavigationLink {
                        CompassPDFToolsView()
                    } label: {
                        Label("Open private PDF reader", systemImage: "doc.text.magnifyingglass")
                    }
                    Text("Extract selectable text or run on-device OCR on scanned PDFs, then export TXT locally. No upload or web view.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }

            if module.id == "health" {
                Section("Apple Health") {
                    NavigationLink {
                        CompassHealthView()
                    } label: {
                        Label("Open activity dashboard", systemImage: "heart.text.square")
                    }
                    Text("Read-only steps, active energy and exercise totals. iOS asks for permission when you open the dashboard and request data.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if module.id == "memory" {
                Section("Encrypted private memory") {
                    NavigationLink {
                        CompassNativeVaultScreen()
                    } label: {
                        Label("Open encrypted notes vault", systemImage: "lock.shield")
                    }
                    Text("AES-GCM encrypted notes with device authentication and in-vault search while unlocked. The old browser vault is not yet connected.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            if isLocalWorkspace {
                Section {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("LOCAL RECORDS")
                                .font(.caption.weight(.bold))
                                .tracking(1.5)
                                .foregroundStyle(.secondary)
                            Text("\(entries.count) saved")
                                .font(.title2.weight(.semibold))
                        }
                        Spacer()
                        Button {
                            showingComposer = true
                        } label: {
                            Label("Add", systemImage: "plus")
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(.vertical, 4)
                }

                Section("Saved in this workspace") {
                    if entries.isEmpty {
                        ContentUnavailableView(
                            "Nothing saved yet",
                            systemImage: module.symbol,
                            description: Text("Add a record. It will be stored locally and remain available without web access.")
                        )
                    } else {
                        ForEach(entries) { entry in
                            VStack(alignment: .leading, spacing: 7) {
                                HStack(alignment: .top) {
                                    if module.id == "planning" || module.id == "automation" {
                                        Button {
                                            entry.isComplete.toggle()
                                            entry.updatedAt = .now
                                        } label: {
                                            Image(systemName: entry.isComplete ? "checkmark.circle.fill" : "circle")
                                                .font(.title3)
                                                .foregroundStyle(entry.isComplete ? .green : .secondary)
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(entry.title)
                                            .font(.headline)
                                            .strikethrough(entry.isComplete)
                                        if !entry.details.isEmpty {
                                            if showSensitivePreviews {
                                                Text(entry.details)
                                                    .font(.subheadline)
                                                    .foregroundStyle(.secondary)
                                            } else {
                                                Label("Details hidden", systemImage: "eye.slash")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                        HStack(spacing: 8) {
                                            Text(entry.category)
                                            if let amount = entry.amount {
                                                Text(amount, format: .currency(code: Locale.current.currency?.identifier ?? "USD"))
                                            }
                                            Text(entry.updatedAt, style: .date)
                                        }
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                            .padding(.vertical, 3)
                            .swipeActions {
                                Button(role: .destructive) {
                                    if confirmDestructive {
                                        pendingDelete = entry
                                    } else {
                                        try? CompassDeletionService.delete([entry], from: modelContext)
                                    }
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            } else {
                Section("Offline availability") {
                    Label("Local workspace shell available", systemImage: "checkmark.circle")
                    Label("Online service unavailable without internet", systemImage: "wifi.slash")
                    Text(offlineMessage)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Migration status") {
                Text(module.status)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("This native workspace is being migrated from the existing Compass web implementation. Local records work independently. Connected providers, live AI, sync and remote actions are not represented as offline features.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(module.name)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { lastModule = module.id }
        .sheet(isPresented: $showingComposer) {
            CompassEntryEditor(module: module)
        }
        .confirmationDialog("Delete this record?", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        ), titleVisibility: .visible) {
            Button("Delete record", role: .destructive) {
                if let pendingDelete { try? CompassDeletionService.delete([pendingDelete], from: modelContext) }
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("This removes the selected record from this iPhone.")
        }
    }
}

struct CompassEntryEditor: View {
    let module: CompassModule
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var title = ""
    @State private var details = ""
    @State private var category = "General"
    @State private var amountText = ""

    private var parsedAmount: Double? {
        guard module.id == "money" else { return nil }
        return Double(amountText.replacingOccurrences(of: ",", with: ""))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Record") {
                    TextField("Title", text: $title)
                    TextField("Category", text: $category)
                    if module.id == "money" {
                        TextField("Amount", text: $amountText)
                            .keyboardType(.decimalPad)
                    }
                    VStack(alignment: .leading) {
                        Text("Details")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        TextEditor(text: $details)
                            .frame(minHeight: 110)
                    }
                }
                Section {
                    Text("Saved on this iPhone. No web connection is needed.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("New \(module.name) record")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let entry = CompassEntry(
                            moduleID: module.id,
                            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
                            details: details,
                            category: category.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "General" : category,
                            amount: parsedAmount
                        )
                        modelContext.insert(entry)
                        dismiss()
                    }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
