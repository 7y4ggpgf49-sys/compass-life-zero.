import SwiftUI
import EventKit
import SwiftData

private enum NativeFeatureStyle {
    static let gold = Color(red: 0.82, green: 0.68, blue: 0.39)
    static let muted = Color.white.opacity(0.58)
    static let panel = Color.white.opacity(0.07)
}

private struct ChatLine: Identifiable {
    let id = UUID()
    let role: String
    let text: String
}

struct AssistantScreen: View {
    @EnvironmentObject private var backend: CompassBackend
    @EnvironmentObject private var voice: CompassVoice
    @State private var draft = ""
    @State private var lines: [ChatLine] = []
    @State private var working = false
    @State private var errorMessage: String?
    @State private var includeMemory = false
    @Query(sort: \CompassMemory.updatedAt, order: .reverse) private var memories: [CompassMemory]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            if lines.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    Image(systemName: "sparkles").font(.largeTitle).foregroundStyle(NativeFeatureStyle.gold)
                                    Text("Talk to Compass").font(.title2.weight(.semibold))
                                    Text("Connect your private backend in Settings. Voice input uses iPhone speech recognition, then sends the transcript to your configured AI provider.")
                                        .foregroundStyle(NativeFeatureStyle.muted)
                                }
                                .padding(.vertical, 24)
                            }
                            ForEach(lines) { line in
                                HStack {
                                    if line.role == "assistant" { bubble(line.text, assistant: true); Spacer(minLength: 28) }
                                    else { Spacer(minLength: 28); bubble(line.text, assistant: false) }
                                }
                                .id(line.id)
                            }
                            if working { ProgressView("Compass is thinking…").tint(NativeFeatureStyle.gold).padding() }
                        }
                        .padding()
                    }
                    .onChange(of: lines.count) { _, _ in
                        if let last = lines.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                if let errorMessage {
                    Text(errorMessage).font(.caption).foregroundStyle(.red).padding(.horizontal)
                }
                Toggle("Include saved memory in this conversation", isOn: $includeMemory)
                    .font(.caption)
                    .tint(NativeFeatureStyle.gold)
                    .padding(.horizontal)
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("Message Compass…", text: $draft, axis: .vertical)
                        .lineLimit(1...4)
                        .padding(12)
                        .background(NativeFeatureStyle.panel, in: RoundedRectangle(cornerRadius: 16))
                    Button {
                        Task { await dictate() }
                    } label: {
                        Image(systemName: voice.listening ? "waveform" : "mic.fill")
                            .font(.title3).foregroundStyle(NativeFeatureStyle.gold)
                            .frame(width: 42, height: 44)
                    }
                    .disabled(working)
                    Button {
                        Task { await send(draft) }
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 30)).foregroundStyle(NativeFeatureStyle.gold)
                    }
                    .disabled(working || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding()
            }
            .background(Color.black)
            .navigationTitle("Assistant")
        }
    }

    private func bubble(_ text: String, assistant: Bool) -> some View {
        Text(text)
            .padding(13)
            .foregroundStyle(.white)
            .background(assistant ? NativeFeatureStyle.panel : Color(red: 0.20, green: 0.17, blue: 0.11), in: RoundedRectangle(cornerRadius: 16))
            .frame(maxWidth: 310, alignment: assistant ? .leading : .trailing)
    }

    private func send(_ text: String, speakResponse: Bool = false) async {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return }
        draft = ""
        errorMessage = nil
        lines.append(ChatLine(role: "user", text: question))
        working = true
        defer { working = false }
        let history = lines.dropLast().suffix(8).map { ["role": $0.role, "content": $0.text] }
        do {
            var outbound = question
            if includeMemory {
                let context = memories.prefix(5).map { "\($0.title): \($0.content)" }.joined(separator: "\n")
                if !context.isEmpty {
                    let prefix = "\n\nUser-approved saved memory for this request:\n"
                    outbound = String((question + prefix + context).prefix(1900))
                }
            }
            let answer = try await backend.ask(outbound, history: Array(history))
            lines.append(ChatLine(role: "assistant", text: answer))
            if speakResponse { voice.speak(answer) }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func dictate() async {
        working = true
        errorMessage = nil
        defer { working = false }
        do {
            let transcript = try await voice.listenOnce()
            await send(transcript, speakResponse: true)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct MoreScreen: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Personal systems") {
                    NavigationLink { TasksScreen() } label: { Label("Tasks", systemImage: "checklist") }
                    NavigationLink { GoalsScreen() } label: { Label("Goals", systemImage: "scope") }
                    NavigationLink { NativeCalendarScreen() } label: { Label("Calendar", systemImage: "calendar") }
                    NavigationLink { NativeReminderScreen() } label: { Label("Reminders", systemImage: "bell.badge") }
                    NavigationLink { NativeMemoryScreen() } label: { Label("Memory", systemImage: "brain") }
                    NavigationLink { NativeVaultSettingsScreen() } label: { Label("Encrypted sync", systemImage: "lock.shield") }
                }
                Section("Connected services") {
                    NavigationLink { NativeFinanceScreen() } label: { Label("Finances", systemImage: "chart.line.uptrend.xyaxis") }
                    NavigationLink { NativeHealthScreen() } label: { Label("Apple Health", systemImage: "heart.text.square") }
                    NavigationLink { NativeWatchScreen() } label: { Label("Apple Watch", systemImage: "applewatch") }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .navigationTitle("More")
        }
    }
}

struct NativeCalendarScreen: View {
    @StateObject private var calendar = CompassCalendar()

    var body: some View {
        List {
            Section {
                Text(calendar.message).font(.caption).foregroundStyle(NativeFeatureStyle.muted)
                Button("Allow access and refresh") { Task { await calendar.requestAndLoad() } }
            }
            Section("Next 30 days") {
                if calendar.events.isEmpty {
                    ContentUnavailableView("No calendar events loaded", systemImage: "calendar", description: Text("Grant calendar access to view your schedule."))
                }
                ForEach(Array(calendar.events.enumerated()), id: \.offset) { _, event in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title ?? "Untitled event").font(.headline)
                        Text(event.startDate.formatted(date: .abbreviated, time: .shortened) + " · " + event.endDate.formatted(date: .omitted, time: .shortened))
                            .font(.caption).foregroundStyle(NativeFeatureStyle.muted)
                        if let location = event.location, !location.isEmpty {
                            Text(location).font(.caption2).foregroundStyle(NativeFeatureStyle.muted)
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.black)
        .navigationTitle("Calendar")
    }
}

struct NativeReminderScreen: View {
    @StateObject private var notifications = CompassNotifications()
    @State private var title = ""
    @State private var date = Calendar.current.date(byAdding: .hour, value: 1, to: .now) ?? .now
    @State private var result = ""

    var body: some View {
        Form {
            Section("Permission") {
                Text(notifications.message).font(.caption)
                Button("Enable notifications") { Task { await notifications.requestPermission() } }
            }
            Section("New reminder") {
                TextField("Reminder", text: $title)
                DatePicker("Date and time", selection: $date, in: Date.now...)
                Button("Schedule reminder") {
                    Task {
                        do {
                            try await notifications.schedule(title: title, at: date)
                            result = "Reminder scheduled on this iPhone."
                            title = ""
                        } catch { result = error.localizedDescription }
                    }
                }
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if !result.isEmpty { Section { Text(result).font(.caption) } }
        }
        .scrollContentBackground(.hidden)
        .background(Color.black)
        .navigationTitle("Reminders")
    }
}

struct NativeHealthScreen: View {
    @StateObject private var health = CompassHealth()

    var body: some View {
        List {
            Section("Apple Health") {
                Text(health.message).font(.caption).foregroundStyle(NativeFeatureStyle.muted)
                Button("Request read-only access") { Task { await health.requestAndLoad() } }
                metric("Steps", value: health.steps.map { Int($0).formatted() } ?? "Not loaded")
                metric("Active energy", value: health.activeCalories.map { "\(Int($0)) kcal" } ?? "Not loaded")
                metric("Exercise", value: health.exerciseMinutes.map { "\(Int($0)) min" } ?? "Not loaded")
            }
            Section {
                Text("Compass requests read-only access to steps, active energy and exercise minutes. Apple controls which data is available. No Health data is sent to the backend by this screen.")
                    .font(.footnote).foregroundStyle(NativeFeatureStyle.muted)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.black)
        .navigationTitle("Health")
    }

    private func metric(_ title: String, value: String) -> some View {
        LabeledContent(title, value: value)
    }
}

struct NativeFinanceScreen: View {
    @EnvironmentObject private var backend: CompassBackend

    var body: some View {
        List {
            Section("Connected accounts") {
                if backend.accounts.isEmpty {
                    ContentUnavailableView("No bank accounts loaded", systemImage: "building.columns", description: Text("Connect an account through an enabled bank provider first."))
                }
                ForEach(backend.accounts) { account in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(account.name).font(.headline)
                        if let mask = account.mask { Text("•••• \(mask)").font(.caption).foregroundStyle(NativeFeatureStyle.muted) }
                        if let current = account.current {
                            Text(current, format: .currency(code: account.currency ?? "USD")).font(.title3.weight(.semibold))
                        }
                    }
                }
            }
            Section("Recent transactions") {
                ForEach(backend.transactions.prefix(40)) { transaction in
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(transaction.name)
                            Text(transaction.date).font(.caption).foregroundStyle(NativeFeatureStyle.muted)
                        }
                        Spacer()
                        Text(transaction.amount, format: .currency(code: transaction.currency ?? "USD"))
                    }
                }
            }
            Section("Credit history") {
                ForEach(backend.creditRecords.suffix(12)) { record in
                    LabeledContent(record.date, value: "\(record.score)")
                }
                if backend.creditRecords.isEmpty {
                    Text("No credit records connected.").font(.caption).foregroundStyle(NativeFeatureStyle.muted)
                }
            }
            Section {
                Button("Refresh connected financial data") { Task { await backend.refreshFinance() } }
                    .disabled(backend.busy || !backend.isConfigured)
                Text("Read-only view of accounts already linked to your Compass backend. This screen does not initiate a new bank connection or transfer money.")
                    .font(.footnote).foregroundStyle(NativeFeatureStyle.muted)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.black)
        .navigationTitle("Finances")
    }
}

struct NativeWatchScreen: View {
    @EnvironmentObject private var watch: CompassWatchBridge
    @Query private var tasks: [CompassTask]
    @Query private var goals: [CompassGoal]

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "applewatch").font(.system(size: 48)).foregroundStyle(NativeFeatureStyle.gold)
            Text(watch.lastMessage).font(.headline)
            Text("Send your current task and goal totals to the paired Compass Watch app.")
                .multilineTextAlignment(.center).foregroundStyle(NativeFeatureStyle.muted)
            Button("Send summary to Apple Watch") {
                watch.sendSummary(
                    openTasks: tasks.filter { !$0.isComplete }.count,
                    goals: goals.filter { !$0.isComplete }.count
                )
            }
            .buttonStyle(.borderedProminent)
            .tint(NativeFeatureStyle.gold)
            .foregroundStyle(.black)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .navigationTitle("Apple Watch")
    }
}

struct NativeBackendSettingsScreen: View {
    @EnvironmentObject private var backend: CompassBackend
    @State private var url = "https://compass-api-production-2ac7877e.up.railway.app"
    @State private var token = ""
    @State private var errorMessage = ""

    var body: some View {
        Form {
            Section("Private backend") {
                TextField("HTTPS backend URL", text: $url)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
                    .autocorrectionDisabled()
                SecureField("Owner token", text: $token)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button("Save secure connection") {
                    do {
                        try backend.configure(url: url, token: token)
                        token = ""
                        errorMessage = "Connection details saved in iPhone Keychain. Tap Test connection."
                    } catch { errorMessage = error.localizedDescription }
                }
                Button("Test connection") { Task { await backend.refreshStatus() } }
                    .disabled(!backend.isConfigured)
                Text(backend.connectionMessage).font(.caption)
                if !errorMessage.isEmpty { Text(errorMessage).font(.caption).foregroundStyle(NativeFeatureStyle.muted) }
            }
            Section("Security") {
                Text("The owner token is stored in the iPhone Keychain and is not written into the app source or repository. Use your private backend token only. Disconnect removes the saved token from this device.")
                    .font(.footnote).foregroundStyle(NativeFeatureStyle.muted)
                Button("Disconnect backend", role: .destructive) { backend.disconnect() }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.black)
        .navigationTitle("Backend connection")
        .onAppear {
            if !backend.baseURL.isEmpty { url = backend.baseURL }
            Task { await backend.refreshStatus() }
        }
    }
}

struct NativeSettingsLinks: View {
    var body: some View {
        NavigationLink { NativeBackendSettingsScreen() } label: {
            Label("Backend connection", systemImage: "lock.shield")
        }
    }
}
