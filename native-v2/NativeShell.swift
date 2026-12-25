import SwiftUI

@main
struct CompassNativeV2App: App {
    var body: some Scene {
        WindowGroup {
            CompassHomeView()
                .preferredColorScheme(.dark)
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

    private var filtered: [CompassModule] {
        guard !search.isEmpty else { return CompassModuleCatalog.all }
        return CompassModuleCatalog.all.filter {
            $0.name.localizedCaseInsensitiveContains(search) ||
            $0.subtitle.localizedCaseInsensitiveContains(search)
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
                    TextField("Search Compass", text: $search)
                        .textFieldStyle(.roundedBorder)
                    Text("WORKSPACES").font(.caption.weight(.bold)).tracking(2).foregroundStyle(.secondary)
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(filtered) { module in
                            NavigationLink(value: module) {
                                VStack(alignment: .leading, spacing: 12) {
                                    Image(systemName: module.symbol)
                                        .font(.system(size: 23, weight: .medium))
                                        .foregroundStyle(Color(red: 0.84, green: 0.70, blue: 0.42))
                                    Text(module.name).font(.headline)
                                    Text(module.subtitle).font(.caption).foregroundStyle(.secondary).multilineTextAlignment(.leading)
                                }
                                .frame(maxWidth: .infinity, minHeight: 112, alignment: .leading)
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
        }
        .tint(Color(red: 0.84, green: 0.70, blue: 0.42))
    }
}

struct CompassModuleView: View {
    let module: CompassModule

    var body: some View {
        List {
            Section {
                Label(module.subtitle, systemImage: module.symbol)
                    .font(.headline)
                Text(module.status)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Section("Feature migration scope") {
                ForEach(module.scope, id: \.self) { item in
                    Label(item, systemImage: "circle.dashed")
                }
            }
            Section("Migration rule") {
                Text("The existing web feature remains the reference implementation until its native replacement passes parity, data-safety and device tests. This screen is a native navigation scaffold, not a claim that the listed feature has already migrated.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .navigationTitle(module.name)
        .navigationBarTitleDisplayMode(.inline)
    }
}
