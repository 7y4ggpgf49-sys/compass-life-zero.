import SwiftUI
import Charts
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
    var navigate: (String) -> Void = { _ in }
    @EnvironmentObject private var backend: CompassBackend
    @EnvironmentObject private var voice: CompassVoice
    @Environment(\.modelContext) private var db
    @State private var localOnly = true
    @State private var draft = ""
    @State private var lines: [ChatLine] = []
    @State private var working = false
    @State private var errorMessage: String?
    @State private var includeMemory = false
    @State private var allowFreeFallback = false
    @State private var immersive = false
    @State private var showOptions = false
    @FocusState private var typing: Bool

    private var options: some View {
        DisclosureGroup(isExpanded: $showOptions) {
                Toggle("Hands-free conversation", isOn: $handsFree)
                    .font(.caption).padding(.horizontal)
                Toggle("Listen when assistant opens", isOn: $autoListen)
                    .font(.caption).padding(.horizontal)
                Toggle("Local commands only", isOn: $localOnly)
                    .padding(.horizontal).font(.caption)
                    .onChange(of: localOnly) { _,_ in includeMemory = false }
                Toggle("Allow free AI routing and question-only backup", isOn: $allowFreeFallback)
                    .disabled(localOnly).font(.caption).padding(.horizontal)
                Toggle("Include recent memories with AI requests", isOn: $includeMemory)
                    .disabled(localOnly)
                    .font(.caption)
                    .tint(NativeFeatureStyle.gold)
                    .padding(.horizontal)

        } label: {
            Label(localOnly ? "Local commands" : "AI chat", systemImage: "slider.horizontal.3")
                .font(.subheadline)
        }.padding(.horizontal)
    }

    private var composer: some View {
                HStack(alignment: .bottom, spacing: 8) {
                    Button { if typing { typing = false } else { voice.stopSpeaking() } } label: {
                        Image(systemName: typing ? "keyboard.chevron.compact.down" : "speaker.slash").frame(width: 44, height: 44)
                    }.accessibilityLabel(typing ? "Hide keyboard" : "Stop speaking")
                    TextField("Message Compass…", text: $draft, axis: .vertical)
                        .focused($typing)
                        .lineLimit(1...4)
                        .padding(12)
                        .background(NativeFeatureStyle.panel, in: RoundedRectangle(cornerRadius: 16))
                    Button {
                        if voice.listening { handsFree = false; voice.stopListening() }
                        else { typing = false; Task { await dictate() } }
                    } label: {
                        Image(systemName: voice.listening ? "waveform" : "mic.fill")
                            .font(.title3).foregroundStyle(NativeFeatureStyle.gold)
                            .frame(width: 42, height: 44)
                    }
                    .disabled(working && !voice.listening)
                    .accessibilityLabel(voice.listening ? "Stop listening" : "Speak to Compass")
                    Button {
                        typing = false
                        Task { await send(draft) }
                    } label: {
                        Image(systemName: "arrow.up.circle.fill")
                            .font(.system(size: 30)).foregroundStyle(NativeFeatureStyle.gold)
                    }
                    .disabled(working || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    .accessibilityLabel("Send message")
                    .sensoryFeedback(.selection, trigger: lines.count)
                }
                .padding()
    }
    @AppStorage("compass.voice.autoListen") private var autoListen = false
    @State private var handsFree = false
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Query(sort: \CompassMemory.updatedAt, order: .reverse) private var memories: [CompassMemory]

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            if !immersive { options }
                            if lines.isEmpty || voice.listening || voice.isSpeaking {
                                VStack(alignment: .leading, spacing: 8) {
                                    CompassGoldField(active: voice.listening || voice.isSpeaking || working, reduced: reduceMotion, amplitude: voice.listening ? voice.inputLevel : voice.outputLevel)
                                        .frame(height: 130)
                                        .accessibilityHidden(true)
                                    if lines.isEmpty { Text("Talk to Compass").font(.title2.weight(.semibold)) }
                                    if lines.isEmpty { Text("Try My day, Add task for tomorrow buy groceries, Add goal, or Remember. Turn off local mode for AI chat.").foregroundStyle(NativeFeatureStyle.muted) }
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
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: lines.count) { _, _ in
                        if let last = lines.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                }
                if voice.listening {
                    Text(voice.message).font(.caption).foregroundStyle(NativeFeatureStyle.gold).padding(.horizontal)
                        .accessibilityLabel("Live transcription: " + voice.message)
                }
                if let errorMessage {
                    Text(errorMessage).font(.caption).foregroundStyle(.red).padding(.horizontal)
                }
                composer

            }
            .background(Color.black)
            .navigationTitle("Assistant")
            .compassPageControls()
            .onChange(of: typing) { _, focused in
                if focused {
                    showOptions = false
                    handsFree = false
                    if voice.listening { voice.stopListening() }
                }
            }
            .task(id: autoListen) {
                if autoListen && !handsFree && scenePhase == .active && !working && !voice.listening {
                    await dictate()
                }
            }
            .task(id: handsFree) {
                guard handsFree else { return }
                while handsFree && scenePhase == .active && !Task.isCancelled {
                    do {
                        try await voice.waitForSpeech()
                        try Task.checkCancellation()
                        if !working && !voice.listening {
                            await dictate()
                            if errorMessage != nil { handsFree = false; break }
                        }
                        try await Task.sleep(nanoseconds: 300_000_000)
                    } catch { break }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase != .active { handsFree = false; voice.stopListening(); voice.stopSpeaking() }
            }
            .onChange(of: handsFree) { _, enabled in
                if !enabled { voice.stopListening() }
            }
            .onDisappear { typing = false; immersive = false; handsFree = false; voice.stopListening(); voice.stopSpeaking() }
            .toolbar(immersive ? .hidden : .visible, for: .tabBar)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { typing = false; immersive.toggle() } label: { Image(systemName: immersive ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }.accessibilityLabel(immersive ? "Exit fullscreen" : "Fullscreen conversation") } }
        }
    }

    private func bubble(_ text: String, assistant: Bool) -> some View {
        Text(text)
            .padding(13)
            .foregroundStyle(.white)
            .background {
                if assistant {
                    CompassParticleSurface().allowsHitTesting(false).accessibilityHidden(true)
                } else {
                    RoundedRectangle(cornerRadius: 16).fill(Color(red: 0.20, green: 0.17, blue: 0.11))
                }
            }
            .overlay {
                if assistant {
                    CompassParticleBorder().allowsHitTesting(false).accessibilityHidden(true)
                }
            }
            .frame(maxWidth: 310, alignment: assistant ? .leading : .trailing)
    }

    private func send(_ text: String, speakResponse: Bool = false) async {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return }
        draft = ""
        errorMessage = nil
        let navigationCommand = question.lowercased().trimmingCharacters(in: .punctuationCharacters)
        let destinations: [String: String] = ["open home": "home", "go home": "home", "open planner": "planner", "show planner": "planner", "open settings": "settings", "open tools": "more", "open more": "more", "open assistant": "assistant"]
        if let destination = destinations[navigationCommand] {
            handsFree = false
            voice.stopListening()
            voice.stopSpeaking()
            typing = false
            immersive = false
            navigate(destination)
            return
        }
        if question.lowercased().hasPrefix("remember my preference:") || question.lowercased().hasPrefix("correct memory:") {
            lines.append(ChatLine(local: true, role: "user", text: question))
            let correction = question.lowercased().hasPrefix("correct memory:")
            let payload = String(question.dropFirst(correction ? "correct memory:".count : "remember my preference:".count))
            let parts = payload.split(separator: "=", maxSplits: 1).map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty, parts[0].count <= 100, parts[1].count <= 2000 else {
                errorMessage = "Use a name = value format."
                return
            }
            let title = correction ? parts[0] : "Preference: " + parts[0]
            let matches = memories.filter { $0.title.caseInsensitiveCompare(title) == .orderedSame }
            guard matches.count <= 1 else { errorMessage = "Multiple matching memories. Review them in Memory first."; return }
            if correction && matches.isEmpty { errorMessage = "No matching memory title. Review your saved memories first."; return }
            do {
                if let existing = matches.first {
                    existing.content = parts[1]
                    existing.updatedAt = .now
                } else {
                    db.insert(CompassMemory(title: title, content: parts[1]))
                }
                try db.save()
                let reply = "Saved locally: " + title
                lines.append(ChatLine(local: true, role: "assistant", text: reply))
                if speakResponse { voice.speak(reply) }
            } catch {
                db.rollback()
                errorMessage = error.localizedDescription
            }
            return
        }
        let intent = LocalIntent.parse(question)
        if intent != .online || localOnly {
            lines.append(ChatLine(local:true,role:"user",text:question))
            do {
                let answer = try LocalActions.answer(intent == .online ? .help : intent,in: db)
                lines.append(ChatLine(local:true,role:"assistant",text:answer))
                if speakResponse { voice.speak(answer) }
            } catch { errorMessage = error.localizedDescription }
            return
        }
        lines.append(ChatLine(role: "user", text: question))
        working = true
        defer { working = false }
        let history = lines.dropLast().filter { !$0.local }.suffix(8).map { ["role": $0.role, "content": $0.text] }
        do {
            var outbound = question
            if includeMemory {
                let queryTokens = MemoryRelevance.tokens(question)
                var ranked: [(index: Int, score: Int)] = []
                for (index, memory) in memories.enumerated() {
                    let score: Int = MemoryRelevance.score(queryTokens, memory.title, memory.content)
                    if score > 0 { ranked.append((index: index, score: score)) }
                }
                ranked.sort { left, right in
                    if left.score == right.score { return left.index < right.index }
                    return left.score > right.score
                }
                var entries: [String] = []
                var seen = Set<String>()
                for entry in ranked {
                    let memory = memories[entry.index]
                    let key = memory.content.lowercased().trimmingCharacters(in: CharacterSet.whitespacesAndNewlines)
                    guard seen.insert(key).inserted else { continue }
                    entries.append(memory.title + ": " + memory.content)
                    if entries.count == 5 { break }
                }
                let context = entries.joined(separator: "\n")
                if !context.isEmpty {
                    let prefix = "\n\nUser-approved saved memory for this request:\n"
                    outbound = question + prefix + String(context.prefix(max(0, 1900 - question.count - prefix.count)))
                }
            }
            let answer: String
            do {
                answer = try await backend.ask(outbound, history: Array(history), freeRouting: allowFreeFallback)
            } catch {
                let failure = error as NSError
                guard allowFreeFallback, !Task.isCancelled,
                      failure.domain == "CompassBackend", [429, 502, 503, 504].contains(failure.code) else { throw error }
                answer = try await backend.askFreeBackup(question)
            }
            lines.append(ChatLine(role: "assistant", text: answer))
            if speakResponse { voice.speak(answer) }
        } catch {
            draft = question
            errorMessage = error.localizedDescription
        }
    }

    private func dictate() async {
        guard !working && !voice.listening else { return }
        working = true
        errorMessage = nil
        defer { working = false }
        do {
            let transcript = try await voice.listenOnce(localOnly: localOnly)
            try Task.checkCancellation()
            guard scenePhase == .active, !typing else { return }
            await send(transcript, speakResponse: true)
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
                Section("Orbital workspace") {
                    CompassOrbitalTools()
                }
                Section("Workspace") {
                    NavigationLink { DailyBook() } label: { Label("Daily log",systemImage:"chart.bar") }
                    NavigationLink { CompassHybridStudio() } label: { Label("Studio",systemImage:"doc.text.viewfinder") }
                    NavigationLink { AgentDesk() } label: { Label("Agents",systemImage:"clock.arrow.circlepath") }
                    NavigationLink { ResearchDesk() } label: { Label("Research and free AI",systemImage:"magnifyingglass") }
                    NavigationLink { NativePublicReasoningScreen() } label: { Label("Public reasoning",systemImage:"brain") }
                    NavigationLink { MailDesk() } label: { Label("Mail",systemImage:"envelope") }
                }
                Section("Personal systems") {
                    NavigationLink { ArchiveImport() } label: { Label("Import backup",systemImage:"square.and.arrow.down") }
                    NavigationLink { TasksScreen() } label: { Label("Tasks", systemImage: "checklist") }
                    NavigationLink { NativeDailyBriefingScreen() } label: { Label("Daily briefing", systemImage: "sun.max") }
                    NavigationLink { GoalsScreen() } label: { Label("Goals", systemImage: "scope") }
                    NavigationLink { NativeCalendarScreen() } label: { Label("Calendar", systemImage: "calendar") }
                    NavigationLink { NativeReminderScreen() } label: { Label("Reminders", systemImage: "bell.badge") }
                    NavigationLink { CompassMemoryConstellation() } label: { Label("Memory", systemImage: "brain") }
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
            .navigationTitle("More").compassPageControls()
        }
    }
}

struct NativeCalendarScreen: View {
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
            Section("Biometric intelligence") {
                if let steps = health.steps {
                    Gauge(value: max(0, min(steps, 10000)), in: 0...10000) {
                        Text("Steps")
                    } currentValueLabel: { Text(Int(steps).formatted()) }
                    .tint(NativeFeatureStyle.gold)
                    Text("Reference target: 10,000 steps").font(.caption)
                }
                if let minutes = health.exerciseMinutes {
                    Gauge(value: max(0, min(minutes, 30)), in: 0...30) {
                        Text("Exercise")
                    } currentValueLabel: { Text("\(Int(minutes)) min") }
                    .tint(NativeFeatureStyle.gold)
                    Text("Reference target: 30 minutes").font(.caption)
                }
            }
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
            Section("Balance overview") {
                ForEach(Array(Set(backend.accounts.compactMap { $0.current == nil ? nil : ($0.currency ?? "USD") })).sorted(), id: \.self) { currency in
                    Chart {
                        ForEach(backend.accounts.filter { ($0.currency ?? "USD") == currency }) { account in
                            if let balance = account.current {
                                BarMark(x: .value("Balance", balance), y: .value("Account", account.name))
                                    .foregroundStyle(NativeFeatureStyle.gold)
                            }
                        }
                    }.frame(minHeight: 120).accessibilityLabel("Account balances in " + currency)
                }
                if backend.accounts.isEmpty { Text("Connect accounts to see balances.") }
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



struct NativeDailyBriefingScreen: View {
    @Query private var tasks: [CompassTask]
    @Query private var goals: [CompassGoal]
    private var today: [CompassTask] {
        tasks.filter { Calendar.current.isDateInToday($0.dueDate) }
    }
    private var overdue: [CompassTask] {
        tasks.filter { !$0.isComplete && $0.dueDate < Calendar.current.startOfDay(for: .now) }
    }
    private var pending: [CompassTask] {
        today.filter { !$0.isComplete }.sorted { $0.dueDate < $1.dueDate }
    }
    var body: some View {
        List {
            Section("Daily progress") {
                LabeledContent("Completed today’s scheduled tasks", value: "\(today.filter { $0.isComplete }.count)/\(today.count)")
                LabeledContent("Overdue tasks", value: "\(overdue.count)")
                LabeledContent("Completed goals", value: "\(goals.filter { $0.isComplete }.count)/\(goals.count)")
            }
            Section("Suggested priorities") {
                if overdue.isEmpty && pending.isEmpty { Text("No overdue or pending tasks scheduled today.") }
                ForEach(Array(overdue.sorted { $0.dueDate < $1.dueDate }.prefix(5))) { task in
                    Label(task.title, systemImage: "exclamationmark.circle")
                }
                ForEach(Array(pending.prefix(5))) { task in
                    LabeledContent(task.title) { Text(task.dueDate, style: .time) }
                }
            }
        }
        .navigationTitle("Daily briefing")
    }
}


struct CompassGoldField: View {
    let active: Bool
    let reduced: Bool
    var amplitude: Double = 0
    @State private var target: CGPoint?
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduced)) { timeline in
            Canvas { context, size in
                let t = reduced ? 0.0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 600)
                let center = target ?? CGPoint(x: size.width / 2, y: size.height / 2)
                let scale = Double(min(size.width, size.height))
                for i in 0..<220 {
                    let n = Double(i)
                    let fraction = (n + 1) / 220
                    let angle = n * 2.399963 + t * (active ? 0.9 : 0.15) + fraction * (active ? 5 : 1)
                    let radius = sqrt(fraction) * scale * 0.43
                    let wave = 1 + 0.22 * sin(t * 1.4 + n * 0.17) + (reduced ? 0 : amplitude * 0.45)
                    let drift = sin(t * 0.5 + n * 0.13) * scale * 0.08
                    let x = center.x + CGFloat(cos(angle) * radius * wave + drift)
                    let y = center.y + CGFloat(sin(angle) * radius * wave * 0.64)
                    let d = CGFloat(0.9 + n.truncatingRemainder(dividingBy: 5) * 0.48)
                    let opacity = 0.25 + 0.65 * (1 + sin(n + t)) / 2
                    let rect = CGRect(x: x, y: y, width: d, height: d)
                    context.fill(Path(ellipseIn: rect), with: .color(NativeFeatureStyle.gold.opacity(opacity)))
                }
            }
        }
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { value in
            if !reduced { target = value.location }
        }.onEnded { _ in target = nil })
        .accessibilityHidden(true)
    }
}

private struct NativePublicReasoningScreen: View {
    @EnvironmentObject private var backend: CompassBackend
    @State private var topic = ""
    @State private var fallback = false
    @State private var approved = false
    @State private var busy = false
    @State private var answer = ""
    @State private var report: CompassBackend.SpecialistReport?
    @State private var sources: [CompassSource] = []
    var body: some View {
        Form {
            Section("Public topic only") {
                TextField("Topic", text: $topic, axis: .vertical)
                    .onChange(of: topic) { _, _ in approved = false }
                Toggle("Allow free provider fallback", isOn: $fallback)
                    .onChange(of: fallback) { _, _ in approved = false }
                Toggle("Approve sending this public topic", isOn: $approved)
                Text("Specialist workflow: research, analysis, then evidence review. Public information only.")
                Button("Run specialist team") { Task { await runTeam() } }
                    .disabled(!approved || !fallback || busy || topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || topic.count > 1000)
                Button("Analyze") { Task { await run(scholarly: false) } }
                    .disabled(!approved || busy || topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Button("Search scholarly sources") { Task { await run(scholarly: true) } }
                    .disabled(!approved || busy || topic.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            if busy { ProgressView() }
            if let report {
                Section(report.complete ? "Workflow completed" : "Workflow incomplete") {
                    ProgressView(value: Double(report.steps.filter { $0.status == "completed" }.count), total: Double(max(1, report.steps.count)))
                        .tint(NativeFeatureStyle.gold)

                    ForEach(report.steps) { step in
                        VStack(alignment: .leading) {
                            Text(step.role.capitalized + ": " + step.status).font(.headline)
                            if let answer = step.answer { Text(answer).textSelection(.enabled) }
                        }
                    }
                }
            }
            if !answer.isEmpty { Section("Result") { Text(answer).textSelection(.enabled) } }
            if !sources.isEmpty {
                Section("Returned sources (not independently verified)") {
                    ForEach(sources) { source in
                        if source.url.scheme == "https" { Link(source.title, destination: source.url) }
                    }
                }
            }
        }.navigationTitle("Public reasoning")
    }
    private func runTeam() async {
        guard approved && fallback && !busy else { return }
        busy = true
        approved = false
        report = nil
        answer = ""
        sources = []
        defer { busy = false }
        do { report = try await backend.runSpecialists(topic) }
        catch { answer = error.localizedDescription }
    }
    private func run(scholarly: Bool) async {
        guard approved && !busy else { return }
        busy = true
        approved = false
        defer { busy = false }
        sources = []
        do {
            let reply: CompassChatReply
            if scholarly { reply = try await backend.researchScholarly(topic) }
            else { reply = try await backend.analyzePublicTopic(topic, allowFallback: fallback) }
            answer = reply.answer
            sources = reply.sources ?? []
        } catch { answer = error.localizedDescription }
    }
}

private enum MemoryRelevance {
    static func tokens(_ text: String) -> Set<String> {
        let ignored: Set<String> = ["the","and","for","with","what","how","you","your","this","that","about","please","would","could"]
        return Set(text.lowercased().split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 && !ignored.contains($0) })
    }
    static func score(_ query: Set<String>, _ title: String, _ content: String) -> Int {
        let titleTokens = tokens(title)
        let bodyTokens = tokens(content)
        return query.intersection(titleTokens).count * 3 + query.intersection(bodyTokens).count
    }
}

private struct CompassParticleBorder: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 12.0, paused: reduced)) { timeline in
        Canvas { context, size in
            let t = reduced ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 60)
            let w = max(1, size.width - 12)
            let h = max(1, size.height - 12)
            let perimeter = 2 * (w + h)
            for i in 0..<90 {
                let p = (CGFloat(i) / 90 * perimeter + CGFloat(t * 8)).truncatingRemainder(dividingBy: perimeter)
                let x: CGFloat
                let y: CGFloat
                if p < w { x = p; y = 0 }
                else if p < w + h { x = w; y = p - w }
                else if p < 2*w + h { x = 2*w+h-p; y = h }
                else { x = 0; y = perimeter-p }
                let d: CGFloat = i % 3 == 0 ? 2 : 1
                context.fill(Path(ellipseIn: CGRect(x: x+6, y: y+6, width: d, height: d)), with: .color(NativeFeatureStyle.gold.opacity(0.4)))
            }
        }
        }
    }
}

private struct CompassMemoryConstellation: View {
    @Query(sort: \CompassMemory.updatedAt, order: .reverse) private var memories: [CompassMemory]
    @State private var search = ""
    @State private var selected: UUID?
    private var visible: [CompassMemory] { memories.filter { search.isEmpty || $0.title.localizedCaseInsensitiveContains(search) || $0.content.localizedCaseInsensitiveContains(search) } }
    var body: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text("Memory constellation").font(.title2.weight(.light))
                Text("\(memories.count) saved memories").foregroundStyle(NativeFeatureStyle.gold)
                TextField("Search memories", text: $search).textFieldStyle(.roundedBorder)
                Canvas { context, size in
                    let center = CGPoint(x: size.width/2, y: size.height/2)
                    for i in 0..<min(memories.count, 60) {
                        let a = Double(i) * 2.399963
                        let r = sqrt(Double(i+1)/60) * Double(min(size.width,size.height)) * 0.44
                        let p = CGPoint(x: center.x+CGFloat(cos(a)*r), y: center.y+CGFloat(sin(a)*r))
                        var line = Path(); line.move(to: center); line.addLine(to: p)
                        context.stroke(line, with: .color(NativeFeatureStyle.gold.opacity(0.15)), lineWidth: 0.5)
                        context.fill(Path(ellipseIn: CGRect(x:p.x-3,y:p.y-3,width:6,height:6)), with: .color(NativeFeatureStyle.gold))
                    }
                }.frame(height: 220).accessibilityHidden(true)
                NavigationLink("Manage saved memories") { NativeMemoryScreen() }.buttonStyle(.bordered)
                ForEach(visible.prefix(60)) { memory in
                    VStack(alignment: .leading) {
                        Text(memory.title).font(.headline)
                        Text(memory.updatedAt, style: .date).font(.caption).foregroundStyle(.secondary)
                        if selected == memory.id { Text(memory.content).font(.body).textSelection(.enabled) }
                        Button(selected == memory.id ? "Collapse" : "Read memory") { selected = selected == memory.id ? nil : memory.id }.font(.caption)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding().background(NativeFeatureStyle.panel, in: RoundedRectangle(cornerRadius: 16))
                }
            }.padding()
        }.background(Color.black).navigationTitle("Memory")
    }
}

private struct CompassOrbitalTools: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        VStack(spacing: 18) {
            NavigationLink { NativePublicReasoningScreen() } label: { Label("Agents", systemImage: "brain") }
            HStack {
                NavigationLink { CompassHybridStudio() } label: { Label("Studio", systemImage: "doc.text") }
                Spacer()
                TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduced)) { timeline in
                    let angle = reduced ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 12) * 30
                    ZStack {
                        Circle().strokeBorder(NativeFeatureStyle.gold.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [3, 5])).frame(width: 64, height: 64).rotationEffect(.degrees(angle))
                        Image(systemName: "sparkles").font(.title).foregroundStyle(NativeFeatureStyle.gold)
                    }
                }.accessibilityHidden(true)
                Spacer()
                NavigationLink { CompassMemoryConstellation() } label: { Label("Memory", systemImage: "circle.hexagongrid") }
            }
            NavigationLink { NativeFinanceScreen() } label: { Label("Finances", systemImage: "chart.bar") }
        }.buttonStyle(.plain).padding(.vertical, 12)
    }
}

private struct CompassHybridStudio: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("STUDIO").font(.caption).tracking(5).foregroundStyle(NativeFeatureStyle.gold)
                Text("Create. Refine. Organize.").font(.largeTitle.weight(.light))
                NavigationLink { NativeStudio() } label: {
                    VStack(alignment: .leading, spacing: 12) {
                        Image(systemName: "doc.text.viewfinder").font(.largeTitle).foregroundStyle(NativeFeatureStyle.gold)
                        Text("Document workspace").font(.headline)
                        Text("Open your existing native Studio tools.").font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
                        .background(NativeFeatureStyle.panel, in: RoundedRectangle(cornerRadius: 20))
                }.buttonStyle(.plain)
                NavigationLink { DailyBook() } label: {
                    Label("Daily notes and records", systemImage: "book").padding()
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(NativeFeatureStyle.panel, in: RoundedRectangle(cornerRadius: 16))
                }.buttonStyle(.plain)
            }.padding(20)
        }.background(Color.black).navigationTitle("Studio")
    }
}

private struct CompassParticleSurface: View {
    @Environment(\.accessibilityReduceMotion) private var reduced
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 15.0, paused: reduced)) { timeline in
            Canvas { context, size in
                let t = reduced ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 120)
                let shape = Path(roundedRect: CGRect(origin: .zero, size: size), cornerRadius: 16)
                var clipped = context
                clipped.clip(to: shape)
                let count = min(700, max(80, Int(size.width * size.height / 85)))
                for i in 0..<count {
                    let n = Double(i)
                    let u = (n * 0.6180339887).truncatingRemainder(dividingBy: 1)
                    let v = (n * 0.7548776662).truncatingRemainder(dividingBy: 1)
                    let x = CGFloat(u) * size.width + CGFloat(sin(t * 0.7 + n) * 2)
                    let y = CGFloat(v) * size.height + CGFloat(cos(t * 0.6 + n) * 2)
                    let d: CGFloat = i % 5 == 0 ? 2 : 1
                    clipped.fill(Path(ellipseIn: CGRect(x: x, y: y, width: d, height: d)), with: .color(NativeFeatureStyle.gold.opacity(0.14)))
                }
            }
        }
    }
}
