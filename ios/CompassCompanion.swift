import EventKit
import CoreLocation
import SwiftUI
import LocalAuthentication
import HealthKit
import UserNotifications
import UniformTypeIdentifiers
import WebKit

// Native companion for the existing Compass web app.
// No account credentials, web-vault key or health data leave the device automatically.
private let compassURL = URL(string: "https://7y4ggpgf49-sys.github.io/compass-life-zero./")!

struct HealthDay: Codable {
    let date: String
    var steps: Double?
    var activeEnergyKcal: Double?
    var exerciseMinutes: Double?
}
struct HealthExport: Codable {
    let version: Int = 1
    let days: [HealthDay]
}
struct HealthFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var bytes: Data
    init(bytes: Data) { self.bytes = bytes }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        bytes = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: bytes)
    }
}

@MainActor
final class CompanionModel: ObservableObject {
    @Published private(set) var unlocked = false
    @Published private(set) var busy = false
    @Published var status = "Unlock this companion with device authentication."
    @Published var exportName = "compass-health.json"
    @Published var document: HealthFile?
    @Published var showingExporter = false
    private let store = HKHealthStore()
    private var generation = 0

    func lock() {
        generation += 1
        unlocked = false
        busy = false
        document = nil
        showingExporter = false
        status = "Companion locked."
    }

    func authenticate() async {
        guard !busy else { return }
        let ticket = generation
        busy = true
        defer { if ticket == generation { busy = false } }
        let context = LAContext()
        var error: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            status = "Set up a device passcode or biometrics in iPhone Settings."
            return
        }
        do {
            let accepted = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: "Unlock your Compass companion")
            guard ticket == generation else { return }
            unlocked = accepted
            status = accepted ? "Companion unlocked. The web vault remains separately protected." : "Authentication was not accepted."
        } catch {
            if ticket == generation { status = "Authentication cancelled or unavailable." }
        }
    }

    private func quantity(_ id: HKQuantityTypeIdentifier) -> HKQuantityType? {
        HKObjectType.quantityType(forIdentifier: id)
    }

    private func dailyTotals(type: HKQuantityType, unit: HKUnit, start: Date, end: Date, calendar: Calendar) async throws -> [Date: Double] {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[Date: Double], Error>) in
            let predicate = HKQuery.predicateForSamples(withStart: start, end: end, options: [])
            let query = HKStatisticsCollectionQuery(quantityType: type,
                quantitySamplePredicate: predicate, options: .cumulativeSum,
                anchorDate: start, intervalComponents: DateComponents(day: 1))
            query.initialResultsHandler = { _, collection, error in
                if let error { continuation.resume(throwing: error); return }
                var values: [Date: Double] = [:]
                collection?.enumerateStatistics(from: start, to: end) { statistics, _ in
                    if let sum = statistics.sumQuantity() {
                        let value = sum.doubleValue(for: unit)
                        if value.isFinite && value >= 0 {
                            values[calendar.startOfDay(for: statistics.startDate)] = value
                        }
                    }
                }
                continuation.resume(returning: values)
            }
            store.execute(query)
        }
    }

    func prepareHealthExport() async {
        guard unlocked && !busy else { return }
        guard HKHealthStore.isHealthDataAvailable(),
              let steps = quantity(.stepCount),
              let energy = quantity(.activeEnergyBurned),
              let exercise = quantity(.appleExerciseTime) else {
            status = "HealthKit is unavailable on this device."
            return
        }
        let ticket = generation
        busy = true
        defer { if ticket == generation { busy = false } }
        do {
            try await store.requestAuthorization(toShare: [], read: Set<HKObjectType>([steps, energy, exercise]))
            guard unlocked && ticket == generation else { return }
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .current
            let today = calendar.startOfDay(for: Date())
            guard let start = calendar.date(byAdding: .day, value: -6, to: today),
                  let end = calendar.date(byAdding: .day, value: 1, to: today) else {
                status = "Unable to calculate the export range."
                return
            }
            // Missing/denied read data is not equivalent to zero. Export only observed totals.
            let stepValues = try await dailyTotals(type: steps, unit: .count(), start: start, end: end, calendar: calendar)
            let energyValues = try await dailyTotals(type: energy, unit: .kilocalorie(), start: start, end: end, calendar: calendar)
            let exerciseValues = try await dailyTotals(type: exercise, unit: .minute(), start: start, end: end, calendar: calendar)
            guard unlocked && ticket == generation else { return }
            let formatter = DateFormatter()
            formatter.calendar = calendar
            formatter.timeZone = calendar.timeZone
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.dateFormat = "yyyy-MM-dd"
            let days: [HealthDay] = (0..<7).compactMap { offset in
                guard let day = calendar.date(byAdding: .day, value: offset, to: start) else { return nil }
                let s = stepValues[day].flatMap { $0 <= 200000 ? $0 : nil }
                let e = energyValues[day].flatMap { $0 <= 15000 ? $0 : nil }
                let x = exerciseValues[day].flatMap { $0 <= 1440 ? $0 : nil }
                guard s != nil || e != nil || x != nil else { return nil }
                return HealthDay(date: formatter.string(from: day), steps: s, activeEnergyKcal: e, exerciseMinutes: x)
            }
            guard !days.isEmpty else {
                status = "No readable HealthKit records. Check Health permissions or recorded activity."
                return
            }
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            exportName = "compass-health.json"
            document = HealthFile(bytes: try encoder.encode(HealthExport(days: days)))
            status = "Prepared \(days.count) recorded days. Export only to a trusted location; the JSON is not encrypted."
            showingExporter = true
        } catch {
            if ticket == generation { status = "Health export failed. Check permissions and try again." }
        }
    }

    func exportCalendar(includeTitles: Bool) async {
        guard unlocked && !busy else { return }
        let ticket = generation
        busy = true
        defer { if ticket == generation { busy = false } }
        do {
            let calendarStore = EKEventStore()
            let granted = try await calendarStore.requestFullAccessToEvents()
            guard unlocked && ticket == generation else { return }
            guard granted else { status = "Calendar access declined."; return }
            let start = Calendar.current.startOfDay(for: Date())
            guard let end = Calendar.current.date(byAdding: .day, value: 30, to: start) else { return }
            let predicate = calendarStore.predicateForEvents(withStart: start, end: end, calendars: nil)
            let events = calendarStore.events(matching: predicate)
            guard !events.isEmpty, events.count <= 2000 else {
                status = "Export requires 1 to 2,000 events."
                return
            }
            let formatter = ISO8601DateFormatter()
            var rows: [[String: Any]] = []
            for event in events {
                guard let from = event.startDate, let to = event.endDate, to >= from else {
                    status = "An event has invalid dates. Export stopped."
                    return
                }
                rows.append(["id": UUID().uuidString, "calendar": "Apple Calendar",
                             "title": includeTitles ? String((event.title ?? "Busy").prefix(250)) : "Busy",
                             "start": formatter.string(from: from), "end": formatter.string(from: to),
                             "allDay": event.isAllDay])
            }
            let bytes = try JSONSerialization.data(withJSONObject: ["version": 1, "events": rows])
            guard bytes.count <= 1_000_000 else { status = "Export too large. Turn off titles."; return }
            exportName = "compass-calendar.json"
            document = HealthFile(bytes: bytes)
            showingExporter = true
        } catch {
            if ticket == generation { status = "Unable to read Calendar. Check permissions." }
        }
    }

    func placeAlert(latitude: String, longitude: String, entering: Bool) async {
        guard unlocked && !busy else { return }
        guard let lat = Double(latitude), let lon = Double(longitude), lat.isFinite, lon.isFinite,
              (-90...90).contains(lat), (-180...180).contains(lon),
              CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else {
            status = "Enter valid decimal coordinates on a device with region monitoring."
            return
        }
        let ticket = generation
        busy = true
        defer { if ticket == generation { busy = false } }
        let center = UNUserNotificationCenter.current()
        do {
            let allowed = try await center.requestAuthorization(options: [.alert, .sound])
            guard unlocked && ticket == generation else { return }
            guard allowed else { status = "Notifications are disabled."; return }
            let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: lat, longitude: lon),
                                          radius: 200, identifier: UUID().uuidString)
            region.notifyOnEntry = entering
            region.notifyOnExit = !entering
            let content = UNMutableNotificationContent()
            content.title = "Compass"
            content.body = entering ? "Arrival check-in" : "Departure check-in"
            content.sound = .default
            let trigger = UNLocationNotificationTrigger(region: region, repeats: false)
            try await center.add(UNNotificationRequest(identifier: "compass-place", content: content, trigger: trigger))
            if ticket == generation { status = "Place alert submitted. Check location and notification permissions." }
        } catch {
            if ticket == generation { status = "Unable to schedule place alert." }
        }
    }

    func scheduleReminder(_ due: Date, agentReview: Bool = false) async {
        guard unlocked && !busy else { return }
        guard due.timeIntervalSinceNow >= 60, due.timeIntervalSinceNow <= 31 * 86400 else {
            status = "Choose a time from one minute to 31 days in the future."
            return
        }
        let ticket = generation
        busy = true
        defer { if ticket == generation { busy = false } }
        do {
            let center = UNUserNotificationCenter.current()
            let granted = try await center.requestAuthorization(options: [.alert, .sound])
            guard unlocked && ticket == generation else { return }
            guard granted else { status = "Notifications are disabled."; return }
            let content = UNMutableNotificationContent()
            content.title = "Compass"
            content.body = agentReview ? "Your scheduled agent review is ready." : "Your scheduled check-in is ready."
            content.sound = .default
            let interval = due.timeIntervalSinceNow
            guard interval >= 1 else { status = "Choose a future time."; return }
            let request = UNNotificationRequest(identifier: "compass-native-\(UUID().uuidString)",
                content: content, trigger: UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false))
            try await center.add(request)
            if ticket == generation { status = "Local notification scheduled. Delivery depends on iPhone settings; web reminders are separate." }
        } catch {
            if ticket == generation { status = "Unable to schedule the local notification." }
        }
    }

    func cancelLocalReminders() async {
        guard unlocked && !busy else { return }
        let ticket = generation
        let center = UNUserNotificationCenter.current()
        let requests = await center.pendingNotificationRequests()
        guard unlocked && ticket == generation else { return }
        center.removePendingNotificationRequests(withIdentifiers: requests.map(\.identifier).filter { $0.hasPrefix("compass-native-") })
        status = "Pending native Compass notifications removed."
    }
}


// The full Compass web workspace runs inside the installed iPhone app.
// The web vault remains a separate vault and still requires its own unlock.
struct CompassWebAppView: UIViewRepresentable {
    private let address = compassURL

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        let address: URL
        init(address: URL) { self.address = address }

        private func isInternal(_ url: URL) -> Bool {
            url.scheme == "https" && url.host == address.host
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                     decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = navigationAction.request.url else {
                decisionHandler(.cancel)
                return
            }
            if url.isFileURL || url.scheme == "about" || isInternal(url) {
                decisionHandler(.allow)
                return
            }
            if ["https", "http", "mailto", "tel"].contains(url.scheme?.lowercased() ?? "") {
                UIApplication.shared.open(url)
            }
            decisionHandler(.cancel)
        }

        func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                     for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
            guard let url = navigationAction.request.url else { return nil }
            if isInternal(url) {
                webView.load(navigationAction.request)
            } else if ["https", "http", "mailto", "tel"].contains(url.scheme?.lowercased() ?? "") {
                UIApplication.shared.open(url)
            }
            return nil
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            showOfflinePage(in: webView)
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            showOfflinePage(in: webView)
        }

        private func showOfflinePage(in webView: WKWebView) {
            let page = """
            <!doctype html><html lang="en"><meta name="viewport" content="width=device-width,initial-scale=1">
            <meta name="color-scheme" content="dark"><title>Compass offline</title>
            <style>body{margin:0;padding:12vh 8vw;background:#0b0b0b;color:#f5f3ee;font:17px -apple-system,system-ui;line-height:1.5}
            main{max-width:34rem;margin:auto}h1{font-size:2rem}p{color:#aaa}a{display:inline-block;margin-top:1rem;padding:13px 18px;border-radius:12px;background:#d5b36c;color:#15120c;text-decoration:none;font-weight:700}</style>
            <main><h1>Compass is offline</h1><p>The workspace could not connect. Check your internet connection, then retry.</p>
            <a href="\(address.absoluteString)">Retry Compass</a></main></html>
            """
            webView.loadHTMLString(page, baseURL: address)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(address: address) }

    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.uiDelegate = context.coordinator
        view.allowsBackForwardNavigationGestures = true
        view.scrollView.contentInsetAdjustmentBehavior = .never
        view.load(URLRequest(url: address, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30))
        return view
    }

    func updateUIView(_ view: WKWebView, context: Context) {
        guard view.url == nil else { return }
        view.load(URLRequest(url: address, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30))
    }
}

struct CompanionView: View {
    @StateObject private var model = CompanionModel()
    @StateObject private var voice = CompassNativeVoice()
    @StateObject private var nativeVault = CompassNativeVault()
    @StateObject private var scan = CompassScanModel()
    @Environment(\.scenePhase) private var scenePhase
    @State private var includeTitles = false
    @State private var arrival = true
    @State private var latitude = ""
    @State private var longitude = ""
    @State private var due = Date().addingTimeInterval(3600)
    @State private var confirmCancel = false
    @State private var voiceApproval = false
    @State private var voiceMinutes = 0

    var body: some View {
        TabView {
        NavigationStack {
            Form {
                Section("Private companion") {
                    Text(model.status).foregroundStyle(.secondary)
                    if model.unlocked {
                        Button("Lock companion") { model.lock() }
                        Link("Open Compass web app", destination: compassURL)
                    } else {
                        Button("Unlock with Face ID or passcode") {
                            Task { await model.authenticate() }
                        }.disabled(model.busy)
                    }
                }
                if model.unlocked {
                    CompassNativeNotesView(vault: nativeVault)
                    CompassScanView(scan: scan, isUnlocked: { model.unlocked })
                    Section("Apple Calendar") {
                        Text("Export 30 days to Planner. The JSON file is unencrypted. Event titles are hidden by default.")
                        Toggle("Include event titles", isOn: $includeTitles)
                        Button("Prepare calendar export") {
                            Task { await model.exportCalendar(includeTitles: includeTitles) }
                        }.disabled(model.busy)
                    }
                    Section("One-time place alert") {
                        Text("One alert at a time, within 200 meters. Use decimal coordinates. Enable Location Services and allow Compass location access in iPhone Settings. Region alerts may not fire if location access is denied or restricted.")
                        Button("Open Compass settings") {
                            if let settingsURL = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(settingsURL)
                            }
                        }
                        TextField("Latitude", text: $latitude)
                        TextField("Longitude", text: $longitude)
                        Toggle("On arrival instead of departure", isOn: $arrival)
                        Button("Set or replace place alert") {
                            Task { await model.placeAlert(latitude: latitude, longitude: longitude, entering: arrival) }
                        }.disabled(model.busy)
                        Button("Cancel place alert", role: .destructive) {
                            UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["compass-place"])
                        }.disabled(model.busy)
                    }
                    Section("Apple Health") {
                        Text("HealthKit access requires an Apple Developer entitlement. The free personal-signing build does not include this capability.")
                    }
                    Section("Compass agent workspace") {
                        Link("Open private intelligence", destination: URL(string: compassURL.absoluteString + "#intelligence")!)
                        Link("Open Compass Studio", destination: URL(string: compassURL.absoluteString + "#studio")!)
                        Link("Open specialist team", destination: URL(string: compassURL.absoluteString + "#agents")!)
                        Link("Open delegated missions", destination: URL(string: compassURL.absoluteString + "#missions")!)
                        Link("Open cloud workers", destination: URL(string: compassURL.absoluteString + "#cloud-agents")!)
                        Link("Open priority review", destination: URL(string: compassURL.absoluteString + "#agent-review")!)
                        Button("Schedule local agent review") {
                            Task { await model.scheduleReminder(due, agentReview: true) }
                        }.disabled(model.busy)
                    }
                    Section("On-device notifications") {
                        DatePicker("Check-in", selection: $due, in: Date()...)
                        Button("Schedule local check-in") {
                            Task { await model.scheduleReminder(due) }
                        }.disabled(model.busy)
                        Button("Cancel pending native check-ins", role: .destructive) {
                            confirmCancel = true
                        }.disabled(model.busy)
                    }
                    Section("Local voice") {
                        Text(voice.status).foregroundStyle(.secondary)
                        if !voice.transcript.isEmpty { Text(voice.transcript) }
                        if voice.listening {
                            Button("Stop listening") { voice.stop() }
                        } else {
                            Button("Listen on device") { Task { await voice.listen() } }
                                .disabled(voice.requesting)
                        }
                        Button("Read proposal aloud") { voice.speakReview() }
                            .disabled(voice.listening || voice.requesting)
                        if let minutes = voice.proposedMinutes, !voice.listening {
                            Button("Review check-in in \(minutes) minutes") {
                                voiceMinutes = minutes
                                voiceApproval = true
                            }.disabled(model.busy || voice.requesting)
                        }
                        Text("Try “remind me in fifteen minutes.” Speech is limited to a local check-in proposal and requires approval before scheduling. No cloud transcription.")
                    }
                    Section("Limits") {
                        Text("The companion does not unlock, synchronize or replace the separate encrypted Compass web vault. No background AI, automatic health upload, or CarPlay entitlement is provided.")
                    }
                }
            }
            .navigationTitle("Compass")
            .tint(Color(red: 0.75, green: 0.57, blue: 0.22))
            .preferredColorScheme(.dark)
            .fileExporter(isPresented: $model.showingExporter, document: model.document, contentType: .json, defaultFilename: model.exportName) { result in
                model.document = nil
                if model.unlocked {
                    switch result {
                    case .success: model.status = "Export saved. Import the file in Compass and delete the unencrypted copy when no longer needed."
                    case .failure: model.status = "Export cancelled or failed."
                    }
                }
            }
            .confirmationDialog("Cancel all pending native Compass check-ins?", isPresented: $confirmCancel) {
                Button("Cancel check-ins", role: .destructive) { Task { await model.cancelLocalReminders() } }
                Button("Keep check-ins", role: .cancel) {}
            }
            .confirmationDialog("Schedule local voice check-in?", isPresented: $voiceApproval) {
                Button("Schedule in \(voiceMinutes) minutes") {
                    guard model.unlocked, (1...1440).contains(voiceMinutes) else { return }
                    let planned = Date().addingTimeInterval(Double(voiceMinutes) * 60 + 2)
                    voice.stop(clear: true)
                    Task { await model.scheduleReminder(planned) }
                }
                Button("Cancel", role: .cancel) {}
            }
            .onChange(of: model.unlocked) { _, unlocked in
                if !unlocked { latitude = ""; longitude = ""; includeTitles = false; voice.stop(clear: true); voiceApproval = false; nativeVault.lock(); scan.clear() }
            }
            .onChange(of: scenePhase) { _, phase in
                if phase == .background { voice.stop(clear: true); nativeVault.lock(); scan.clear(); model.lock() }
            }
        }
        .tabItem { Label("Companion", systemImage: "lock.shield") }
        if model.unlocked {
            NavigationStack {
                CompassWebAppView()
                    .ignoresSafeArea(edges: .bottom)
                    .navigationTitle("Compass")
                    .navigationBarTitleDisplayMode(.inline)
            }
            .tabItem { Label("Workspace", systemImage: "sparkles") }
        }
        }
        .preferredColorScheme(.dark)
    }
}

@main
struct CompassCompanionApp: App {
    var body: some Scene {
        WindowGroup { CompanionView() }
    }
}
