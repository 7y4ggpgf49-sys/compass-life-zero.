import SwiftUI
import Charts
import EventKit
import UserNotifications
import SwiftData

private typealias NativeFeatureStyle = CompassStyle


struct AssistantScreen: View {
    var navigate: (String) -> Void = { _ in }
    @EnvironmentObject private var backend: CompassBackend
    @EnvironmentObject private var voice: CompassVoice
    @Environment(\.modelContext) private var db
    @State private var localOnly = true
    @AppStorage("compass.model6") private var automatic = true
    @State private var allowPrivate = false
    @State private var autoSchedule = false
    @State private var assistantVisible = false
    @State private var voiceFailures = 0
    private func stopConversation() {
        handsFree = false
        activeRequest = UUID()
        voice.stopPrivate()
        voice.stopListening()
        voice.stopSpeaking()
        voice.releaseIfIdle()
    }
    private var deviceAI: Bool { CompassIntelligence.available && (localOnly || automatic) }
    private var modeLabel: String {
        if localOnly { return deviceAI ? "On-device AI" : "Local commands" }
        return automatic ? "Automatic AI" : "Backend AI"
    }
    private var voiceTools: some View {
        HStack {
            Button { typing = false; handsFree.toggle() } label: {
                Label(handsFree ? "End hands-free" : "Hands-free", systemImage: handsFree ? "stop.fill" : "waveform")
            }.disabled(voice.privateActive || (working && !handsFree))
            Spacer()
            Button { connectedStatus = true } label: {
                Label(modeLabel, systemImage: "slider.horizontal.3")
            }.disabled(working || voice.privateActive)
        }.font(.subheadline).buttonStyle(.bordered).padding(.horizontal)
    }
    @State private var draft = ""
    @StateObject private var journal = CompassJournal()
    private var lines: [ChatLine] { journal.saved.lines }
    @State private var reviewing = false
    @State private var erase = false

    @State private var routeMessage = ""
    @State private var restored = false
    @State private var connectedStatus = false
    @State private var activeRequest = UUID()
    @State private var rememberHistory = false
    private var destinations: [String] { CompassDestination.names }
    @EnvironmentObject private var pages: CompassPageHistory
    private func contextFor(_ question: String, device: Bool) -> [[String:String]] {
        let allowed = lines.filter { line in
            (!line.local || (device && line.device == true)) && (rememberHistory || !priorIDs.contains(line.id))
        }
        let rows = allowed.map { ["role":$0.role, "content":$0.text] }
        return CompassRequestPolicy.context(rows, question: question, limit: device ? 4 : 8)
    }
    private var actions: some View {
        Menu {
            if CompassIntelligence.available {
                Button("Private voice · 5 minutes") { allowPrivate = true }
            }
            Button("Start a plan") { draft = "Plan: "; typing = true }
            if journal.saved.plan != nil { Button("Review saved plan") { reviewing = true } }
            Menu("Open page") {
                ForEach(destinations, id: \.self) { name in Button(name.capitalized) { typing = false; pages.show(name) } }
            }
            Button("Chat settings") { connectedStatus = true }
            Button("Clear conversation", role: .destructive) { erase = true }
        } label: { Image(systemName: "ellipsis.circle") }.accessibilityLabel("Assistant actions")
        .disabled(working || voice.listening || voice.privateActive)
    }
    private var chatSettings: some View {
        NavigationStack {
            Form {
                Section("Assistant") {
                    Toggle("Keep chat on iPhone", isOn: $localOnly)
                        .onChange(of: localOnly) { _, _ in includeMemory = false; allowFreeFallback = false; rememberHistory = false }
                    Toggle("Allow free routing and question-only backup", isOn: $allowFreeFallback).disabled(localOnly)
                    Toggle("Include relevant memories and preferences", isOn: $includeMemory)
                    Toggle("Include previous sessions", isOn: $rememberHistory)
                    Text("Up to 300 messages stay on this device. Requests use recent messages and one relevant earlier exchange when available. Previous sessions are opt-in. Local commands stay private.").font(.caption)
                }
                Section("Intelligence") {
                    LabeledContent("iPhone AI", value: CompassIntelligence.available ? "Available" : "Unavailable")
                    Toggle("Choose model automatically", isOn: $automatic).disabled(localOnly)
                    Text("Automatic tries the iPhone model for short everyday questions. Other requests use your backend only when online chat is enabled.").font(.caption)
                    Toggle("Save explicit task lists automatically", isOn: $autoSchedule)
                    Text("For typed Plan lists with two or more steps, skip review and schedule every 30 minutes. AI drafts always require review.").font(.caption)
                }
                CompassVoicePanel()
                Section("Connection") {
                    Text(backend.connectionMessage)
                    Button("Test backend") { Task { await backend.refreshStatus() } }.disabled(!backend.isConfigured)
                    NavigationLink("Configure backend") { NativeBackendSettingsScreen() }
                }
                Section("Examples") {
                    Text("Plan tomorrow: edit photos; send invoice; update portfolio")
                    Text("Run: add task edit photos; add goal build a portfolio")
                    Text("Change my workout time to 7 PM")
                    Text("Plan: start a photography business")
                    Text("Complete task edit photos")
                    Text("Move task to tomorrow send invoice")
                    Text("Remember my workout time is 8 PM")
                    Text("Update my workout time is 7 PM")
                    Text("Open finances")
                }
            }.navigationTitle("Chat settings").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { connectedStatus = false } } }
        }
    }
    @State private var priorIDs = Set<UUID>()
    private var journalBar: some View {
        VStack(spacing: 4) {
            if !journal.problem.isEmpty { Text(journal.problem).foregroundStyle(.orange) }
            if !working, let pending = journal.saved.pending {
                HStack {
                    Button("Restore unsent message") { draft = pending; typing = true }.disabled(!draft.isEmpty && draft != pending)
                    Spacer()
                    Button("Dismiss") { journal.pending(nil) }
                }
            }
            if let plan = journal.saved.plan {
                Button(plan.approved ? "Resume interrupted plan" : "Review plan · \(plan.steps.count) steps") {
                    typing = false; reviewing = true
                }.disabled(working)
            }
            if !routeMessage.isEmpty && !typing { Text(routeMessage).foregroundStyle(.secondary) }
        }.font(.caption).padding(.horizontal)
    }
    private func preparePlan(_ question: String, spoken: Bool) {
        if journal.saved.plan != nil {
            errorMessage = "Review or discard the saved plan first."
            draft = question
            reviewing = true
            return
        }
        let tomorrow = question.lowercased().hasPrefix("plan tomorrow")
        let goal = String(question.dropFirst(tomorrow ? 13 : 4)).trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ":")))
        guard !goal.isEmpty, goal.count <= 600 else {
            errorMessage = "Enter a goal of up to 600 characters after Plan:"
            draft = question
            return
        }
        let names = CompassRequestPolicy.split(goal)
        guard !names.isEmpty, names.count <= 12, names.allSatisfy({ $0.count <= 240 }) else {
            errorMessage = "Use 1–12 steps, each up to 240 characters."
            draft = question
            return
        }
        let titles = names.count > 1 ? names : ["Define the outcome for " + goal, "Take the first step toward " + goal, "Review progress on " + goal]
        let cal = Calendar.current
        let day = cal.date(byAdding: .day, value: 1, to: Date.now) ?? .now
        let start = tomorrow ? (cal.date(bySettingHour: 9, minute: 0, second: 0, of: day) ?? day) : Date.now.addingTimeInterval(900)
        let plan = CompassDraftPlan.make(goal, steps: titles, start: start, source: names.count > 1 ? "Your steps · 30-minute spacing" : "Local starter outline · edit before saving")
        if journal.stage(plan) {
            journal.append(ChatLine(local: true, role: "user", text: question))
            handsFree = false; typing = false
            if autoSchedule && !spoken && names.count > 1 && plan.steps.count == names.count {
                journal.apply(in: db)
                reviewing = journal.saved.plan != nil
            } else { reviewing = true }
        }
    }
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
                Toggle("Keep chat on iPhone", isOn: $localOnly)
                    .padding(.horizontal).font(.caption)
                    .onChange(of: localOnly) { _,_ in includeMemory = false; allowFreeFallback = false; rememberHistory = false }
                Toggle("Allow free AI routing and question-only backup", isOn: $allowFreeFallback)
                    .disabled(localOnly).font(.caption).padding(.horizontal)
                Toggle("Include relevant memories and preferences", isOn: $includeMemory)
                    .font(.caption)
                    .tint(NativeFeatureStyle.gold)
                    .padding(.horizontal)

        } label: {
            Label(modeLabel, systemImage: "slider.horizontal.3")
                .font(.subheadline)
        }.padding(.horizontal)
    }

    private var composer: some View {
                HStack(alignment: .bottom, spacing: 8) {
                    Button { if typing { typing = false } else { voice.stopSpeaking(); voice.releaseIfIdle() } } label: {
                        Image(systemName: typing ? "keyboard.chevron.compact.down" : "speaker.slash").frame(width: 44, height: 44)
                    }.accessibilityLabel(typing ? "Hide keyboard" : "Stop speaking")
                    TextField("Message Compass…", text: $draft, axis: .vertical)
                        .focused($typing)
                        .frame(minHeight: 22)
                        .accessibilityLabel("Message Compass")
                        .lineLimit(1...4)
                        .padding(12)
                        .background(NativeFeatureStyle.panel, in: RoundedRectangle(cornerRadius: 16))
                        .contentShape(Rectangle())
                        .simultaneousGesture(TapGesture().onEnded { typing = true })
                        .overlay(RoundedRectangle(cornerRadius: 16).stroke(typing ? CompassStyle.gold : .clear).allowsHitTesting(false))
                    Button {
                        if voice.listening { stopConversation() }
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
        CompassStack(tab: "assistant") {
            VStack(spacing: 0) {
                if immersive {
                    HStack {
                        Button { typing = false; immersive = false } label: { Label("Exit", systemImage: "arrow.down.right.and.arrow.up.left").frame(minHeight: 44) }
                        Spacer()
                        if !voice.privateActive {
                            Button { typing = false; handsFree.toggle() } label: { Label(handsFree ? "End" : "Hands-free", systemImage: "waveform") }.disabled(working && !handsFree)
                        }
                        Spacer()
                        actions
                    }.padding(.horizontal).background(CompassStyle.panel)
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            if !immersive && !voice.privateActive { options }
                            if lines.isEmpty || voice.listening || voice.isSpeaking {
                                VStack(alignment: .leading, spacing: 8) {
                                    CompassGoldField(active: voice.listening || voice.isSpeaking || working, reduced: reduceMotion, amplitude: voice.listening ? voice.inputLevel : voice.outputLevel)
                                        .frame(height: 130)
                                        .accessibilityHidden(true)
                                    if lines.isEmpty { Text("Talk to Compass").font(.title2.weight(.semibold)) }
                                    if lines.isEmpty { Text("Try “Plan tomorrow: gym; groceries” or “Open calendar”. Use the menu for AI settings.").foregroundStyle(NativeFeatureStyle.muted) }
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
                    .simultaneousGesture(TapGesture().onEnded { typing = false })
                    .onChange(of: typing) { _, active in
                        if active, let last = lines.last { withAnimation { proxy.scrollTo(last.id, anchor: .bottom) } }
                    }
                    .onAppear { if let last = lines.last { proxy.scrollTo(last.id, anchor: .bottom) } }
                    .onChange(of: lines.last?.id) { _, _ in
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
                journalBar
                if voice.listening || voice.isSpeaking || handsFree || voice.privateActive || working {
                    CompassVoiceStrip(thinking: working, continuous: handsFree, stop: stopConversation)
                } else if !typing && !immersive { voiceTools }
                if !voice.privateActive { composer }

            }
            .background(Color.black)
            .navigationTitle(immersive ? "" : "Assistant")
            .toolbar(immersive ? .hidden : .visible, for: .navigationBar)
            .confirmationDialog("Start up to five minutes of on-device voice Q&A? The microphone may stay active after switching apps or locking. Say Stop listening to end. No saved chat, memories or actions.", isPresented: $allowPrivate, titleVisibility: .visible) {
                Button("Start private voice") {
                    typing = false
                    stopConversation()
                    voice.startPrivate()
                }
            }

            .sheet(isPresented: $reviewing) { PlanReviewScreen(journal: journal, online: !localOnly, backup: allowFreeFallback) }
            .sheet(isPresented: $connectedStatus) { chatSettings }
            .confirmationDialog("Clear all saved messages and the pending question on this device?", isPresented: $erase, titleVisibility: .visible) {
                Button("Clear conversation", role: .destructive) { journal.clearChat(); draft = ""; routeMessage = "" }
            }
            .onAppear {
                assistantVisible = true
                if !restored {
                    priorIDs = Set(lines.map(\.id))
                    restored = true
                    if journal.saved.plan?.approved == true { journal.apply(in: db) }
                }
            }
            .compassPageControls()
            .onChange(of: typing) { _, focused in
                if focused {
                    showOptions = false
                    handsFree = false
                    if voice.listening { voice.stopListening() }
                }
            }
            .onChange(of: working) { _, value in pages.voiceBusy = value }
            .task(id: pages.pendingVoice) {
                guard let input = pages.pendingVoice, !working, pages.current == "assistant", pages.here.path.isEmpty else { return }
                pages.pendingVoice = nil
                Task { @MainActor in
                    guard pages.current == "assistant", scenePhase == .active else { return }
                    await send(input, speakResponse: true)
                }
            }
            .task(id: autoListen) {
                if autoListen && pages.pendingVoice == nil && !voice.privateActive && !handsFree && scenePhase == .active && !working && !voice.listening {
                    await dictate()
                }
            }
            .task(id: handsFree) {
                guard handsFree, !voice.privateActive else { return }
                voiceFailures = 0
                while handsFree && scenePhase == .active && !Task.isCancelled {
                    do {
                        if !voice.barge || voice.interrupted { try await voice.waitForSpeech() }
                        try Task.checkCancellation()
                        if !working && !voice.listening && !typing && !reviewing && !connectedStatus {
                            await dictate()
                            if errorMessage != nil { handsFree = false; break }
                        }
                        try await Task.sleep(nanoseconds: 100_000_000)
                    } catch { break }
                }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background {
                    activeRequest = UUID()
                    if !voice.privateActive { stopConversation() }
                }
            }
            .onChange(of: handsFree) { _, enabled in
                if !enabled && !voice.privateActive { voice.stopListening(); voice.releaseIfIdle() }
            }
            .onDisappear {
                pages.voiceBusy = false
                assistantVisible = false
                typing = false; immersive = false
                if !voice.privateActive { stopConversation() }
            }
            .toolbar(immersive ? .hidden : .visible, for: .tabBar)
            .toolbar { ToolbarItemGroup(placement: .topBarTrailing) { actions; Button { typing = false; immersive.toggle() } label: { Image(systemName: immersive ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right") }.accessibilityLabel(immersive ? "Exit fullscreen" : "Fullscreen conversation") } }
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
        routeMessage = ""
        if CompassVoice.stopCommand(question) { stopConversation(); return }
        if navigationCommand == "start hands free" || navigationCommand == "start hands-free" { handsFree = true; return }
        if navigationCommand.hasPrefix("open ") {
            let name = String(navigationCommand.dropFirst(5))
            if self.destinations.contains(name) {
                handsFree = false; voice.stopListening(); voice.stopSpeaking()
                typing = false; immersive = false; pages.show(name)
                return
            }
        }
        if navigationCommand == "review plan" || navigationCommand == "resume plan" {
            if journal.saved.plan != nil { handsFree = false; reviewing = true }
            else { errorMessage = "No saved plan." }
            return
        }
        if question.lowercased().hasPrefix("plan:") || question.lowercased().hasPrefix("plan tomorrow:") || question.lowercased().hasPrefix("plan tomorrow ") || question.lowercased().hasPrefix("make a plan for ") {
            let request = question.lowercased().hasPrefix("make a plan for ") ? "Plan: " + String(question.dropFirst(16)) : question
            preparePlan(request, spoken: speakResponse)
            return
        }
        if let destination = destinations[navigationCommand] {
            handsFree = false
            voice.stopListening()
            voice.stopSpeaking()
            typing = false
            immersive = false
            navigate(destination)
            return
        }
        if navigationCommand == "go back" || navigationCommand == "go forward" {
            stopConversation()
            if navigationCommand == "go back" { pages.back() } else { pages.forward() }
            return
        }
        if question.lowercased().hasPrefix("run:") {
            guard !speakResponse else { errorMessage = "Type a Run list to confirm multiple actions."; draft = question; return }
            do {
                let result = try LocalActions.runBatch(String(question.dropFirst(4)), in: db)
                journal.append(ChatLine(local: true, role: "user", text: question))
                journal.append(ChatLine(local: true, role: "assistant", text: result))
            } catch { draft = question; errorMessage = error.localizedDescription }
            return
        }
        let divider = question.lowercased().hasPrefix("change my ") ? " to " : " is "
        let spokenPreference = ["remember my ", "update my ", "correct my ", "change my "].first { question.lowercased().hasPrefix($0) && question.range(of: divider, options: .caseInsensitive) != nil }
        if spokenPreference != nil || question.lowercased().hasPrefix("remember my preference:") || question.lowercased().hasPrefix("correct memory:") {
            journal.append(ChatLine(local: true, role: "user", text: question))
            let correction = question.lowercased().hasPrefix("correct memory:") || spokenPreference == "correct my " || spokenPreference == "update my " || spokenPreference == "change my "
            let prefix = spokenPreference ?? (correction ? "correct memory:" : "remember my preference:")
            var payload = String(question.dropFirst(prefix.count))
            if spokenPreference != nil, let range = payload.range(of: divider, options: .caseInsensitive) {
                payload.replaceSubrange(range, with: "=")
            }
            let parts = payload.components(separatedBy: "=").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty, parts[0].count <= 100, parts[1].count <= 2000 else {
                errorMessage = "Use a name = value format."
                return
            }
            let title = correction && spokenPreference == nil ? parts[0] : "Preference: " + parts[0]
            var matches = memories.filter { $0.title.caseInsensitiveCompare(title) == .orderedSame }
            if correction && matches.isEmpty {
                matches = memories.filter { $0.title.caseInsensitiveCompare("Preference: " + parts[0]) == .orderedSame }
            }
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
                journal.append(ChatLine(local: true, role: "assistant", text: reply))
                if speakResponse { voice.speak(reply) }
            } catch {
                db.rollback()
                errorMessage = error.localizedDescription
            }
            return
        }
        let intent = LocalIntent.parse(question)
        if intent != .online || (localOnly && !deviceAI) {
            journal.append(ChatLine(local:true,role:"user",text:question))
            do {
                let answer = try LocalActions.answer(intent == .online ? .help : intent,in: db)
                journal.append(ChatLine(local:true,role:"assistant",text:answer))
                if speakResponse { voice.speak(answer) }
            } catch { errorMessage = error.localizedDescription }
            return
        }
        let ticket = UUID()
        activeRequest = ticket
        journal.pending(question)
        working = true
        defer { working = false }
        let history = contextFor(question, device: false)
        do {
            var outbound = question
            if includeMemory {
                let queryTokens = MemoryRelevance.tokens(question)
                var ranked: [(index: Int, score: Int)] = []
                for (index, memory) in memories.enumerated() {
                    let preference = memory.title.lowercased().hasPrefix("preference:")
                    let exact = queryTokens.intersection(MemoryRelevance.tokens(memory.title)).count
                    let score: Int = MemoryRelevance.score(queryTokens, memory.title, memory.content) + exact * 3 + (preference && exact > 0 ? 5 : 0)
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
            if deviceAI && (localOnly || !backend.isConfigured || CompassIntelligence.localFirst(question)) {
                do {
                    let deviceHistory = contextFor(question, device: true)
                    let result = try await CompassIntelligence.reply(outbound, history: deviceHistory)
                    guard ticket == activeRequest, scenePhase != .background else { return }
                    journal.finish(question, result, device: true)
                    routeMessage = "On-device AI"
                    if speakResponse && scenePhase == .active { voice.speak(result) }
                    return
                } catch {
                    guard !localOnly, backend.isConfigured, ticket == activeRequest, !Task.isCancelled else { throw error }
                }
            }
            guard !localOnly, ticket == activeRequest else { return }
            let (answer, backup) = try await backend.routedReply(outbound, history: history, allowBackup: allowFreeFallback && !includeMemory, original: question)
            guard ticket == activeRequest, scenePhase != .background else { return }
            journal.finish(question, answer)
            routeMessage = backup ? "Question-only backup" : "Compass backend"
            if speakResponse && scenePhase == .active { voice.speak(answer) }
        } catch {
            if draft.isEmpty { draft = question }
            errorMessage = error.localizedDescription
        }
    }

    private func dictate() async {
        guard !working && !voice.listening && !voice.privateActive else { return }
        working = true
        errorMessage = nil
        defer { working = false }
        do {
            let transcript = try await voice.listenOnce(localOnly: localOnly, overlap: handsFree && voice.barge)
            voiceFailures = 0
            if !handsFree { voice.releaseIfIdle() }
            try Task.checkCancellation()
            guard scenePhase == .active, assistantVisible, !typing, !voice.privateActive else { return }
            await send(transcript, speakResponse: true)
        } catch is CancellationError {
            return
        } catch {
            let issue = error as NSError
            if handsFree && issue.domain == "CompassVoice" && issue.code == 4 { return }
            if handsFree && !(issue.domain == "CompassVoice" && [2,3,5].contains(issue.code)) && voiceFailures < 3 {
                voiceFailures += 1
                routeMessage = "Reconnecting microphone · " + String(voiceFailures)
                try? await Task.sleep(nanoseconds: UInt64(voiceFailures) * 450_000_000)
                return
            }
            voice.releaseIfIdle()
            errorMessage = error.localizedDescription
        }
    }
}

struct CompassDestination: View {
    static var names: [String] {
        ["tasks","goals","calendar","reminders","memory","finances","agents","studio","research","mail","briefing","daily log","backend","sync","profile","public reasoning","import backup","editor","saved memories"]
    }
    let name: String
    @ViewBuilder var body: some View {
        switch name {
        case "tasks": TasksScreen()
        case "goals": GoalsScreen()
        case "calendar": NativeCalendarScreen()
        case "reminders": NativeReminderScreen()
        case "memory": CompassMemoryConstellation()
        case "finances": NativeFinanceScreen()
        case "agents": AgentDesk()
        case "studio": CompassHybridStudio()
        case "research": ResearchDesk()
        case "mail": MailDesk()
        case "briefing": NativeDailyBriefingScreen()
        case "daily log": DailyBook()
        case "backend": NativeBackendSettingsScreen()
        case "sync": NativeVaultSettingsScreen()
        case "profile": CompassProfilePanel()
        case "public reasoning": NativePublicReasoningScreen()
        case "import backup": ArchiveImport()
        case "editor": NativeStudio()
        case "saved memories": NativeMemoryScreen()
        default: Text("Page unavailable")
        }
    }

}
struct MoreScreen: View {
    var body: some View {
        CompassStack(tab: "more") {
            List {
                Section("Orbital workspace") {
                    CompassOrbitalTools()
                }
                Section("Workspace") {
                    NavigationLink(value: "daily log") { Label("Daily log",systemImage:"chart.bar") }
                    NavigationLink(value: "studio") { Label("Studio",systemImage:"doc.text.viewfinder") }
                    NavigationLink(value: "agents") { Label("Agents",systemImage:"clock.arrow.circlepath") }
                    NavigationLink(value: "research") { Label("Research and free AI",systemImage:"magnifyingglass") }
                    NavigationLink(value: "public reasoning") { Label("Public reasoning",systemImage:"brain") }
                    NavigationLink(value: "mail") { Label("Mail",systemImage:"envelope") }
                }
                Section("Personal systems") {
                    NavigationLink(value: "import backup") { Label("Import backup",systemImage:"square.and.arrow.down") }
                    NavigationLink(value: "tasks") { Label("Tasks", systemImage: "checklist") }
                    NavigationLink(value: "briefing") { Label("Daily briefing", systemImage: "sun.max") }
                    NavigationLink(value: "goals") { Label("Goals", systemImage: "scope") }
                    NavigationLink(value: "calendar") { Label("Calendar", systemImage: "calendar") }
                    NavigationLink(value: "reminders") { Label("Reminders", systemImage: "bell.badge") }
                    NavigationLink(value: "memory") { Label("Memory", systemImage: "brain") }
                    NavigationLink(value: "sync") { Label("Encrypted sync", systemImage: "lock.shield") }
                }
                Section("Connected services") {
                    NavigationLink(value: "finances") { Label("Finances", systemImage: "chart.line.uptrend.xyaxis") }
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
        NavigationLink(value: "backend") {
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
    @State private var pulse = 0
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: reduced)) { timeline in
            Canvas { context, size in
                let t = reduced ? 0.0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 600)
                let origin = CGPoint(x: size.width / 2, y: size.height / 2)
                let center = reduced ? origin : target ?? origin
                let scale = Double(min(size.width, size.height))
                for i in 0..<220 {
                    let n = Double(i)
                    let fraction = (n + 1) / 220
                    let angle = n * 2.399963 + t * (active ? 0.9 : 0.15) + fraction * (active ? 5 : 1)
                    let radius = sqrt(fraction) * scale * 0.43
                    let wave = 1 + 0.14 * sin(t * 1.4 + n * 0.17) + (reduced ? 0 : min(1, amplitude) * (0.32 + 0.16 * sin(n * 0.25 + t * 5)))
                    let drift = sin(t * 0.5 + n * 0.13) * scale * 0.08
                    let x = center.x + CGFloat(cos(angle) * radius * wave + drift)
                    let y = center.y + CGFloat(sin(angle) * radius * wave * 0.64)
                    let d = CGFloat(0.9 + n.truncatingRemainder(dividingBy: 5) * 0.48)
                    let opacity = min(1, 0.25 + 0.6 * (1 + sin(n + t)) / 2 + (reduced ? 0 : amplitude * 0.3))
                    let rect = CGRect(x: x, y: y, width: d, height: d)
                    context.fill(Path(ellipseIn: rect), with: .color(NativeFeatureStyle.gold.opacity(opacity)))
                }
            }
        }
        .contentShape(Rectangle())
        .simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { value in
            if !reduced { target = value.location }
        }.onEnded { _ in
            pulse += 1
            let stamp = pulse
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 420_000_000)
                if stamp == pulse { target = nil }
            }
        })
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
                NavigationLink("Manage saved memories", value: "saved memories").buttonStyle(.bordered)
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
            NavigationLink(value: "agents") { Label("Agents", systemImage: "brain") }
            HStack {
                NavigationLink(value: "studio") { Label("Studio", systemImage: "doc.text") }
                Spacer()
                TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduced)) { timeline in
                    let angle = reduced ? 0 : timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 12) * 30
                    ZStack {
                        Circle().strokeBorder(NativeFeatureStyle.gold.opacity(0.25), style: StrokeStyle(lineWidth: 1, dash: [3, 5])).frame(width: 64, height: 64).rotationEffect(.degrees(angle))
                        Image(systemName: "sparkles").font(.title).foregroundStyle(NativeFeatureStyle.gold)
                    }
                }.accessibilityHidden(true)
                Spacer()
                NavigationLink(value: "memory") { Label("Memory", systemImage: "circle.hexagongrid") }
            }
            NavigationLink(value: "finances") { Label("Finances", systemImage: "chart.bar") }
        }.buttonStyle(.plain).padding(.vertical, 12)
    }
}

private struct CompassHybridStudio: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("STUDIO").font(.caption).tracking(5).foregroundStyle(NativeFeatureStyle.gold)
                Text("Create. Refine. Organize.").font(.largeTitle.weight(.light))
                NavigationLink(value: "editor") {
                    VStack(alignment: .leading, spacing: 12) {
                        Image(systemName: "doc.text.viewfinder").font(.largeTitle).foregroundStyle(NativeFeatureStyle.gold)
                        Text("Document workspace").font(.headline)
                        Text("Open your existing native Studio tools.").font(.caption).foregroundStyle(.secondary)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(20)
                        .background(NativeFeatureStyle.panel, in: RoundedRectangle(cornerRadius: 20))
                }.buttonStyle(.plain)
                NavigationLink(value: "daily log") {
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
