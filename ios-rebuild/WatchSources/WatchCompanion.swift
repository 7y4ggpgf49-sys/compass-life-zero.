import SwiftUI
import UserNotifications
import WatchConnectivity

struct WatchCompanion: View {
    @EnvironmentObject private var bridge: WatchDataBridge
    @State private var ounces = 8
    @State private var minutes = 30
    @State private var workout = ""
    @State private var phrase = ""
    @State private var requestID:UUID?
    @State private var answer = ""
    @State private var approval: WatchDataBridge.Offer?
    @State private var alerts = Set<String>()
    @AppStorage("watch.privacy") private var covered = true
    @State private var revealed = false
    @Environment(\.scenePhase) private var phase
    @Environment(\.isLuminanceReduced) private var dimmed
    private let center = UNUserNotificationCenter.current()

    var body: some View {
        ScrollView {
            VStack(spacing: 10) {
                Text("COMPASS").tracking(2).font(.caption.bold()).foregroundStyle(.yellow)
                if covered && (!revealed || dimmed || phase != .active) {
                    Button("Reveal summary") { revealed = true }
                } else {
                    Text(bridge.status).font(.caption2).foregroundStyle(.secondary)
                    if let tasks = bridge.openTasks, let goals = bridge.goals {
                        Text("\(tasks) open tasks • \(goals) goals").bold()
                    }
                    TimelineView(.periodic(from: Date(), by: 60)) { tick in
                        briefing(tick.date)
                    }
                    TextField("Quick command", text: $phrase)
                    Button("Ask Friday on iPhone") { ask() }.disabled(phrase.isEmpty || requestID != nil)
                    Button("Run command") { command() }
                    Button("Send draft to Friday") {
                        if bridge.capture("Friday",amount:1,note:phrase) { phrase = "" }
                    }.disabled(phrase.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    Stepper("Water • \(ounces) oz",value:$ounces,in:1...128)
                    Button("Send water entry") { _ = bridge.capture("Water (oz)",amount:ounces,note:"Watch") }
                    TextField("Workout",text:$workout)
                    Stepper("\(minutes) min",value:$minutes,in:1...720)
                    Button("Send workout") {
                        if bridge.capture("Training (min)",amount:minutes,note:workout) { workout = "" }
                    }.disabled(workout.isEmpty)
                    Text("Approve entries on your iPhone in Apple Watch.").font(.caption2)
                    Text("Type or dictate “next”, “goals”, “due”, or “complete 1”.").font(.caption2)
                    if !answer.isEmpty { Text(answer).font(.footnote) }
                    ForEach(Array(bridge.offers.enumerated()), id: \.element.id) { index, item in
                        VStack {
                            Text("\(index + 1). " + item.title).bold()
                            if let due = item.due { Text(due.formatted()).font(.caption2) }
                            Button(bridge.queued.contains(item.id) ? "Awaiting review" : "Request completion") {
                                approval = item
                            }.disabled(bridge.queued.contains(item.id))
                            if let due = item.due, due > Date() {
                                Button(alerts.contains(item.id) ? "Cancel alert" : "Alert at due time") {
                                    Task { await toggleAlert(item, due: due) }
                                }
                            }
                        }.padding(.vertical, 6)
                    }
                    if !bridge.captures.isEmpty {
                        Text("\(bridge.captures.count) awaiting iPhone receipts")
                        Button("Retry saved entries") { bridge.retryCaptures(manual:true) }
                        ForEach(bridge.captures) { item in
                            VStack {
                                Text(item.kind+" • "+item.sent.formatted(date:.abbreviated,time:.shortened))
                                if item.expired { Text("Older than seven days. Review on iPhone before re-entering.") }
                                if !item.note.isEmpty { Text(item.note) }
                                Button("Stop retrying",role:.destructive) { bridge.cancelCapture(item) }
                            }
                        }
                    }
                    if !bridge.queued.isEmpty {
                        Text("\(bridge.queued.count) pending reviews")
                        Button("Retry pending transfers") { bridge.flush() }
                    }
                    Toggle("Cover on wrist down", isOn: $covered)
                    if covered { Button("Hide now") { revealed = false } }
                }
            }.padding(.horizontal, 6)
        }.privacySensitive()
        .onChange(of: dimmed) { _, dim in if dim { revealed = false } }
        .onChange(of: phase) { _, state in
            if state == .active { bridge.retryCaptures() }
            if state != .active { requestID = nil; revealed = false; phrase = ""; answer = ""; approval = nil }
        }
        .task(id:requestID) {
            guard let token = requestID else { return }
            do { try await Task.sleep(for:.seconds(22)) } catch { return }
            guard requestID == token else { return }
            requestID = nil
            answer = "No reply in time. Try again or send a draft."
        }
        .task(id: bridge.offers.map(\.id)) {
            let requests = await center.pendingNotificationRequests()
            alerts = Set(requests.filter { $0.identifier.hasPrefix("due.") }.map { String($0.identifier.dropFirst(4)) })
        }
        .alert("Ask iPhone to complete this task?", isPresented: Binding(
            get: { approval != nil }, set: { if !$0 { approval = nil } }
        ), presenting: approval) { task in
            Button("Confirm completion") { bridge.request(task) }
            Button("Cancel", role: .cancel) {}
        } message: { task in Text(task.title + ". Preapproved tasks complete while Compass is unlocked. Others need review on iPhone.") }
    }

    @ViewBuilder private func briefing(_ now: Date) -> some View {
        let data = bridge.briefing
        if let stamp = data["asOf"], Calendar.current.isDate(Date(timeIntervalSince1970: Double(stamp)), inSameDayAs: now) {
            Text("Briefing • " + Date(timeIntervalSince1970: Double(stamp)).formatted(date: .omitted, time: .shortened)).font(.caption2)
            if let today = data["today"], let late = data["late"] { Text("\(today) due today • \(late) overdue") }
            if let finished = data["finished"], let total = data["total"], total > 0 {
                ProgressView("Goals \(finished)/\(total)", value: Double(finished), total: Double(total)).tint(.yellow)
            }
            ForEach(bridge.appointments.indices,id:\.self) { i in Text(bridge.appointments[i]) }
            ForEach(["Income","Expense"],id:\.self) { name in
                if let cents = data[name] {
                    Text(name + " " + (Double(cents)/100).formatted(.currency(code:"USD")))
                }
            }
            ForEach(["Water (oz)", "Protein (g)", "Training (min)", "Sleep (min)"], id: \.self) { kind in
                if let amount = data[kind] { Text("\(kind) • \(amount)").font(.caption) }
            }
        } else { Text("Send today’s briefing from iPhone.").font(.caption) }
    }

    private func ask() {
        guard WCSession.default.isReachable else { answer = "Open Compass on iPhone or send a draft."; return }
        let token = UUID()
        let original = phrase
        requestID = token
        answer = "Asking Friday…"
        WCSession.default.sendMessage(["question":String(phrase.prefix(600))],replyHandler:{ reply in
            let value = reply["answer"] as? String ?? "Try again."
            Task { @MainActor in
                guard requestID == token, phase == .active else { return }
                requestID = nil
                answer = value
                if phrase == original { phrase = "" }
            }
        },errorHandler:{ _ in
            Task { @MainActor in
                if requestID == token { requestID = nil; answer = "No response. Check your iPhone." }
            }
        })
    }

    private func command() {
        requestID = nil
        let words = phrase.lowercased().trimmingCharacters(in: .punctuationCharacters).split(separator: " ")
        phrase = ""
        answer = ""
        switch String(words.first ?? "") {
        case "next": answer = bridge.offers.first?.title ?? "No tasks shared."
        case "goals": answer = bridge.goals.map { "\($0) active goals." } ?? "Sync first."
        case "due":
            let due = bridge.offers.filter { ($0.due ?? .distantFuture) <= Date() }
            answer = "\(due.count) shared tasks due so far."
        case "complete":
            guard words.count == 2, let n = Int(words[1]), n > 0, n <= bridge.offers.count else {
                answer = "Use a listed task number."; return
            }
            approval = bridge.offers[n - 1]
        default: answer = "Try next, goals, due, or complete 1."
        }
    }

    private func toggleAlert(_ item: WatchDataBridge.Offer, due: Date) async {
        let key = "due." + item.id
        if alerts.contains(item.id) {
            center.removePendingNotificationRequests(withIdentifiers: [key])
            alerts.remove(item.id)
            return
        }
        do {
            guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                answer = "Allow notifications in Settings."; return
            }
            guard due > Date(), bridge.offers.contains(where: { $0.id == item.id }) else { return }
            let content = UNMutableNotificationContent()
            content.title = "Compass"
            content.body = "A shared task is due."
            content.sound = .default
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, due.timeIntervalSinceNow), repeats: false)
            try await center.add(UNNotificationRequest(identifier: key, content: content, trigger: trigger))
            alerts.insert(item.id)
        } catch { answer = error.localizedDescription }
    }
}
