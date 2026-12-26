import SwiftUI
import EventKit
import UserNotifications
import SwiftData

private enum NativeFeatureStyle {
    static let gold = Color(red: 0.82, green: 0.68, blue: 0.39)
    static let muted = Color.white.opacity(0.58)
    static let panel = Color.white.opacity(0.07)
}

private struct ChatLine: Identifiable {
    let id = UUID()
    var local = false
    let role: String
    let text: String
}

struct AssistantScreen: View {
    @EnvironmentObject private var backend: CompassBackend
    @EnvironmentObject private var voice: CompassVoice
    @Environment(\.modelContext) private var db
    @AppStorage("compass.assistant.forceLocal") private var forceLocal = false
    @StateObject private var calendar = CompassCalendar()
    @State private var configured = false
    private var localOnly: Bool { forceLocal || !configured }
    @Environment(\.scenePhase) private var voicePhase
    @State private var voiceSession: Task<Void, Never>?
    @State private var handsFree = false
    @State private var allowOnlineSpeech = false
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
                                    Text("Try “What’s my schedule tomorrow?”, “Show my reminders” or “Add task buy groceries”. Calendar and task answers stay out of AI chat history.")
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
                            if working && !voice.listening && !voice.speaking { ProgressView("Compass is thinking…").tint(NativeFeatureStyle.gold).padding() }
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
                if configured {
                    Toggle("Local commands only", isOn: $forceLocal)
                        .padding(.horizontal).font(.caption)
                        .disabled(working || voiceSession != nil)
                    if !localOnly {
                        Text("Other questions go to " + (URL(string: backend.baseURL)?.host ?? "your private backend"))
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } else {
                    NavigationLink("Connect a private AI backend") { NativeBackendSettingsScreen() }
                        .font(.caption)
                }
                Toggle("Include recent memories with AI requests", isOn: $includeMemory)
                    .disabled(localOnly || working || voiceSession != nil)
                    .font(.caption)
                    .tint(NativeFeatureStyle.gold)
                    .padding(.horizontal)
                if voice.listening {
                    HStack(spacing: 3) {
                        ForEach(voice.levels.indices, id: \.self) { index in
                            Capsule().fill(NativeFeatureStyle.gold)
                                .frame(width: 4, height: 3 + 23 * CGFloat(voice.levels[index]))
                        }
                    }.frame(height: 26).accessibilityHidden(true)
                    Text(voice.partial.isEmpty ? "Listening…" : voice.partial)
                        .lineLimit(3).font(.callout)
                } else if voice.speaking {
                    Text("Friday is speaking").font(.caption)
                }
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("Message Compass…", text: $draft, axis: .vertical)
                        .lineLimit(1...4)
                        .padding(12)
                        .background(NativeFeatureStyle.panel, in: RoundedRectangle(cornerRadius: 16))
                    Button {
                        if voiceSession != nil { stopVoice() }
                        else { voiceSession = Task { await dictate() } }
                    } label: {
                        Image(systemName: voiceSession != nil ? "stop.circle.fill" : "mic.fill")
                            .font(.title3).foregroundStyle(NativeFeatureStyle.gold)
                            .frame(width: 42, height: 44)
                    }
                    .accessibilityLabel(voiceSession == nil ? "Start voice request" : "Stop voice conversation")
                    .disabled(working && voiceSession == nil)
                    Button {
                        Task { await send(draft) }
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 30)).foregroundStyle(NativeFeatureStyle.gold)
                    }
                    .disabled(working || voiceSession != nil || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding()
            }
            .modifier(AssistantGoldField(level: voice.levels.last ?? 0, listening: voice.listening,
                                         speaking: voice.speaking, turn: lines.count))
            .navigationTitle("Assistant")
            .onAppear { configured = backend.isConfigured }
            .onChange(of: backend.baseURL) { _, _ in
                configured = backend.isConfigured
                includeMemory = false
                lines.removeAll()
                stopVoice()
            }
            .onChange(of: localOnly) { _, _ in includeMemory = false }
            .toolbar {
                Menu {
                    NavigationLink("Saved chats") { ConversationArchive() }
                    Button("Save chat on this device") {
                        let transcript = lines.map { $0.role + " · " + $0.text }.joined(separator: "\n\n")
                        let batch = ModelContext(db.container)
                        batch.insert(DailyRecord("Chat archive", transcript, 0))
                        do { try batch.save(); errorMessage = "Saved in Saved chats." }
                        catch { errorMessage = error.localizedDescription }
                    }.disabled(lines.isEmpty || working || voiceSession != nil)
                    Button("Clear this conversation", role: .destructive) { lines = []; errorMessage = nil }
                        .disabled(working || voiceSession != nil)
                    Toggle("Listen again after replies", isOn: $handsFree)
                    Toggle("Allow Apple online dictation when connected", isOn: $allowOnlineSpeech)
                        .disabled(localOnly || voiceSession != nil)
                } label: { Label("Voice settings", systemImage: "waveform.circle") }
            }
            .onDisappear { stopVoice() }
            .onChange(of: voicePhase) { _, phase in
                if phase == .background || (phase == .inactive && (voice.listening || voice.speaking)) { stopVoice() }
            }
        }
    }

    private func bubble(_ text: String, assistant: Bool) -> some View {
        Text(text)
            .padding(13)
            .foregroundStyle(.white)
            .background(assistant ? NativeFeatureStyle.panel : Color(red: 0.20, green: 0.17, blue: 0.11), in: RoundedRectangle(cornerRadius: 16))
            .anchorPreference(key: AssistantBubbleBounds.self, value: .bounds) { $0 }
            .frame(maxWidth: 310, alignment: assistant ? .leading : .trailing)
    }

    private func send(_ text: String, speakResponse: Bool = false) async {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !working, !Task.isCancelled else { return }
        working = true
        defer { working = false }
        if !speakResponse { draft = "" }
        errorMessage = nil
        let intent = LocalIntent.parse(question)
        if intent != .online || localOnly {
            lines.append(ChatLine(local:true,role:"user",text:question))
            do {
                let answer: String
                if intent == .online {
                    answer = configured ? "Local mode is on. Turn off Local commands only for AI questions." :
                        "Connect your private backend for AI questions. You can still ask about your calendar, tasks or reminders."
                } else {
                    answer = try await LocalActions.answer(intent, in: db, calendar: calendar)
                }
                try Task.checkCancellation()
                lines.append(ChatLine(local:true,role:"assistant",text:answer))
                if speakResponse { try await voice.speak(answer) }
            } catch { errorMessage = error.localizedDescription }
            return
        }
        guard question.utf16.count <= 2000 else {
            errorMessage = "Shorten this question to 2,000 characters or fewer."
            if !speakResponse { draft = question }
            return
        }
        let origin = backend.baseURL
        let request = ChatLine(local: true, role: "user", text: question)
        lines.append(request)
        let history = lines.dropLast().filter { !$0.local }.suffix(8).map { ["role": $0.role, "content": $0.text] }
        do {
            var outbound = question
            if includeMemory {
                let context = memories.prefix(5).map { "\($0.title): \($0.content)" }.joined(separator: "\n")
                if !context.isEmpty {
                    let prefix = "\n\nUser-approved saved memory for this request:\n"
                    var remaining = 2000 - question.utf16.count - prefix.utf16.count
                    var excerpt = ""
                    for character in context {
                        remaining -= String(character).utf16.count
                        if remaining < 0 { break }
                        excerpt.append(character)
                    }
                    if !excerpt.isEmpty { outbound += prefix + excerpt }
                }
            }
            let privateContext = includeMemory
            let answer = try await backend.ask(outbound, history: Array(history), allowBackup: !privateContext)
            try Task.checkCancellation()
            guard backend.baseURL == origin, let index = lines.firstIndex(where: { $0.id == request.id }) else { return }
            lines[index].local = privateContext
            lines.append(ChatLine(local: privateContext, role: "assistant", text: answer))
            if speakResponse { try await voice.speak(answer) }
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func stopVoice() {
        voiceSession?.cancel()
        voice.stop()
    }

    @MainActor
    private func dictate() async {
        errorMessage = nil
        defer {
            voiceSession = nil
            if Task.isCancelled { errorMessage = nil }
        }
        do {
            repeat {
                try Task.checkCancellation()
                guard voicePhase == .active else { return }
                let transcript = try await voice.listenOnce(localOnly: localOnly || !allowOnlineSpeech)
                try Task.checkCancellation()
                guard voicePhase == .active else { return }
                if handsFree && ["go to sleep", "stop listening"].contains(transcript.lowercased().trimmingCharacters(in: .punctuationCharacters)) { return }
                await send(transcript, speakResponse: true)
            } while handsFree && errorMessage == nil
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct MoreScreen: View {
    var body: some View {
        NavigationStack {
            List {
                Section("Workspace") {
                    NavigationLink { LifeModules() } label: { Label("Life systems", systemImage: "square.grid.2x2") }
                    NavigationLink { WeeklyInsights() } label: { Label("Insights and alerts", systemImage: "chart.bar") }
                    NavigationLink { SpecialistDesk() } label: { Label("Local specialists", systemImage: "person.3") }
                    NavigationLink { ToolLibrary() } label: { Label("Tools", systemImage: "square.grid.3x3") }
                    NavigationLink { ProgressDesk() } label: { Label("Progress and habits", systemImage: "flag") }
                    NavigationLink { OfficeDesk() } label: { Label("Documents and spreadsheets", systemImage: "tablecells") }
                    NavigationLink { MediaDesk() } label: { Label("Photos and PDF", systemImage: "photo") }
                    NavigationLink { DailyBook() } label: { Label("Daily log",systemImage:"chart.bar") }
                    NavigationLink { NativeStudio() } label: { Label("Studio",systemImage:"doc.text.viewfinder") }
                    NavigationLink { AgentDesk() } label: { Label("Agents",systemImage:"clock.arrow.circlepath") }
                    NavigationLink { ResearchDesk() } label: { Label("Research and free AI",systemImage:"magnifyingglass") }
                    NavigationLink { MailDesk() } label: { Label("Mail",systemImage:"envelope") }
                    NavigationLink { MessageDesk() } label: { Label("Compose text or email", systemImage: "square.and.pencil") }
                }
                Section("Personal systems") {
                    NavigationLink { ArchiveImport() } label: { Label("Import backup",systemImage:"square.and.arrow.down") }
                    NavigationLink { TasksScreen() } label: { Label("Tasks", systemImage: "checklist") }
                    NavigationLink { GoalsScreen() } label: { Label("Goals", systemImage: "scope") }
                    NavigationLink { NativeCalendarScreen() } label: { Label("Calendar", systemImage: "calendar") }
                    NavigationLink { NativeReminderScreen() } label: { Label("Reminders", systemImage: "bell.badge") }
                    NavigationLink { NativeMemoryScreen() } label: { Label("Memory", systemImage: "brain") }
                    NavigationLink { NativeVaultSettingsScreen() } label: { Label("Encrypted sync", systemImage: "lock.shield") }
                }
                Section("Connected services") {
                    NavigationLink { NativeFinanceScreen() } label: { Label("Finances", systemImage: "chart.line.uptrend.xyaxis") }
                    #if PERSONAL_BUILD
                    Text("Personal edition • Apple Health, Watch and widgets require the full signed build.").font(.footnote)
                    #else
                    NavigationLink { NativeHealthScreen() } label: { Label("Apple Health", systemImage: "heart.text.square") }
                    NavigationLink { NativeWatchScreen() } label: { Label("Apple Watch", systemImage: "applewatch") }
                    #endif
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color.black)
            .navigationTitle("More")
        }
    }
}

struct NativeCalendarScreen: View {
    @State private var editing: CalendarEditor.Selection?
    @StateObject private var calendar = CompassCalendar()
    @State private var title = ""
    @State private var start = Date().addingTimeInterval(3600)
    @State private var length = 30
    @State private var saving = false

    var body: some View {
        List {
            Section {
                Text(calendar.message).font(.caption).foregroundStyle(NativeFeatureStyle.muted)
                Button("Allow access and refresh") { Task { await calendar.requestAndLoad() } }
            }
            Section("New Apple Calendar event") {
                TextField("Title", text:$title)
                DatePicker("Start",selection:$start)
                Stepper("\(length) minutes",value:$length,in:5...480,step:5)
                Button("Check conflicts and save") {
                    saving = true
                    Task {
                        if await calendar.add(title,start:start,end:start.addingTimeInterval(Double(length)*60)) { title = "" }
                        saving = false
                    }
                }
            }.disabled(saving)
            Section("Next 30 days") {
                if calendar.events.isEmpty {
                    ContentUnavailableView("No calendar events loaded", systemImage: "calendar", description: Text("Grant calendar access to view your schedule."))
                }
                ForEach(Array(calendar.events.enumerated()), id: \.offset) { _, event in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(event.title ?? "Untitled event").font(.headline)
                        Text(event.startDate.formatted(date: .abbreviated, time: .shortened) + " · " + event.endDate.formatted(date: .omitted, time: .shortened))
                            .font(.caption).foregroundStyle(NativeFeatureStyle.muted)
                        if event.calendar?.allowsContentModifications == true {
                            Button("Edit in Calendar") { editing = CalendarEditor.Selection(event: event) }
                                .buttonStyle(.borderless)
                        }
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
        .sheet(item: $editing, onDismiss: { Task { await calendar.requestAndLoad() } }) { selection in
            CalendarEditor(selection: selection, store: calendar.store) { editing = nil }
        }
    }
}

struct NativeReminderScreen: View {
    @StateObject private var notifications = CompassNotifications()
    @State private var title = ""
    @State private var date = Calendar.current.date(byAdding: .hour, value: 1, to: .now) ?? .now
    @State private var frequency = "Once"
    @State private var pending: [UNNotificationRequest] = []
    private func reload() async {
        pending = await UNUserNotificationCenter.current().pendingNotificationRequests().filter { $0.content.title == "Compass" }
    }
    @State private var result = ""

    var body: some View {
        Form {
            Section("Permission") {
                Text(notifications.message).font(.caption)
                Button("Enable notifications") { Task { await notifications.requestPermission() } }
            }
            Section("New reminder") {
                TextField("Reminder", text: $title)
                Picker("Repeat",selection: $frequency) {
                    ForEach(["Once","Daily","Weekly"],id: \.self) { Text($0) }
                }
                if frequency == "Once" { DatePicker("Date and time",selection: $date,in: Date.now...) }
                else if frequency == "Daily" { DatePicker("Time",selection: $date,displayedComponents: .hourAndMinute) }
                else { DatePicker("Weekday and time",selection: $date); Text("Repeats every " + date.formatted(.dateTime.weekday(.wide))) }
                Button("Schedule reminder") {
                    Task {
                        do {
                            try await notifications.schedule(title: title, at: date, frequency: frequency)
                            await reload()
                            result = "Reminder scheduled on this iPhone."
                            title = ""
                        } catch { result = error.localizedDescription }
                    }
                }
                .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            AppleRemindersSection()
            Section("Scheduled on this iPhone") {
                ForEach(pending,id: \.identifier) { item in
                    VStack(alignment: .leading) {
                        Text(item.content.body)
                        if let date = (item.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate() {
                            Text(date.formatted()).font(.caption)
                        }
                    }.swipeActions { Button("Cancel",role: .destructive) {
                        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [item.identifier])
                        pending.removeAll { $0.identifier == item.identifier }
                    } }
                }
            }.task { await reload() }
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
                Button("Request read-only access and refresh") { Task { await health.requestAndLoad() } }
                    .disabled(health.loading)
                if health.loading { ProgressView() }
                ForEach(health.readings) { reading in
                    LabeledContent(reading.id, value: reading.value)
                }
            }
            Section {
                Text("Choose what to share from activity, workouts, nutrition, sleep, heart rate and weight. Totals are for today. Heart rate and weight show the most recent reading with its date. Missing or private measurements are unavailable. This screen keeps readings on your device.")
                    .font(.footnote).foregroundStyle(NativeFeatureStyle.muted)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Color.black)
        .navigationTitle("Health")
    }

}

struct NativeFinanceScreen: View {
    @EnvironmentObject private var backend: CompassBackend

    var body: some View {
        List {
            Section("On this device") {
                NavigationLink("Monthly budget") { MonthlyBudget() }
                NavigationLink("Income, debt and recurring expenses") { FinanceReview() }
                NavigationLink("Bills and subscriptions") { BillDesk() }
                NavigationLink("Reconcile CSV") { LedgerImport() }
                NavigationLink("Manual transactions") { DailyBook() }
            }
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
                Text(backend.financeMessage)
                Button("Sync transactions from linked bank") { Task { await backend.refreshFinance(sync: true) } }
                    .disabled(backend.busy || !backend.isConfigured)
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
            Text("Home queues your open task and goal counts. The latest summary replaces older totals when your Watch reconnects.")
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
            if let status = backend.status {
                Section("Connected AI • this session") {
                    if status.chatProvider == "Groq" {
                        Button("Discover Groq models") { Task { await backend.discoverModels() } }
                        Picker("Chat model", selection: $backend.selectedModel) {
                            Text("Server default").tag("")
                            ForEach(backend.chatModels, id: \.self) { Text($0).tag($0) }
                        }
                        if !backend.modelMessage.isEmpty { Text(backend.modelMessage).font(.caption) }
                    }
                    if status.freeBackup == true {
                        Toggle("Allow automatic OpenRouter backup", isOn: $backend.useFreeBackup)
                        Text("If primary chat fails or reaches a limit, send the current question alone to OpenRouter free providers. No backup for requests with saved memories. Leave off for sensitive questions.")
                            .font(.footnote)
                    }
                    Text("Research: " + (status.research == true ? "configured" : "off"))
                    Text("Cloud sync: " + (status.cloud == true ? "configured" : "off"))
                }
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

