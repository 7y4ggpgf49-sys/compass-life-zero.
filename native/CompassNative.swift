import SwiftUI
import WebKit
import PDFKit
import LocalAuthentication
import EventKit
import CoreLocation
import UserNotifications
import UniformTypeIdentifiers

// Native companion: device authentication, live read-only calendar, region reminders.
@main struct CompassNativeApp: App {
    @Environment(\.scenePhase) private var phase
    @StateObject private var gate = DeviceGate()
    @StateObject private var places = RegionReminders()
    var body: some Scene {
        WindowGroup {
            Group {
                if gate.unlocked {
                    TabView {
                        CompassWebView().tabItem { Label("Life OS", systemImage: "safari") }
                        NativeCalendarView().tabItem { Label("Calendar", systemImage: "calendar") }
                        PlacesView(model: places).tabItem { Label("Places", systemImage: "location") }
                        HealthExportView().tabItem { Label("Health", systemImage: "heart") }
                        NativeReminderView().tabItem { Label("Reminders", systemImage: "bell") }
                        NativePDFView().tabItem { Label("PDF", systemImage: "doc.text") }
                        VStack(spacing: 20) {
                            Text("Compass").font(.largeTitle.bold())
                            Text("Native companion. The browser vault is separately protected by its own passphrase.")
                            Link("Open Compass Life OS", destination: URL(string: "https://7y4ggpgf49-sys.github.io/compass-life-zero./")!)
                            Button("Lock now") { gate.lock() }
                        }.padding().tabItem { Label("Compass", systemImage: "shield") }
                    }
                } else {
                    VStack(spacing: 18) {
                        Image(systemName: "lock.shield").font(.system(size: 54))
                        Text("Compass").font(.largeTitle.bold())
                        Text(gate.message).multilineTextAlignment(.center)
                        Button("Unlock with Face ID or device passcode") { gate.authenticate() }.buttonStyle(.borderedProminent)
                    }.padding()
                }
            }.overlay { if phase == .background { Color.black.ignoresSafeArea() } }.preferredColorScheme(.dark)
            .onChange(of: phase) { _, new in if new == .background { gate.lock() } }
        }
    }
}
@MainActor final class DeviceGate: ObservableObject {
    @Published private(set) var unlocked = false
    @Published private(set) var message = "Authenticate to open the native companion."
    private var context: LAContext?
    private var generation = 0
    func lock() { generation += 1; context?.invalidate(); context = nil; unlocked = false }
    func authenticate() {
        guard context == nil else { return }
        let ctx = LAContext(); var error: NSError?
        guard ctx.canEvaluatePolicy(.deviceOwnerAuthentication, error: &error) else {
            message = "Set a device passcode in Settings before using Compass."; return
        }
        generation += 1; let current = generation; context = ctx
        ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "Unlock Compass on this iPhone") { success, _ in
            Task { @MainActor in
                guard self.generation == current else { return }
                self.context = nil; self.unlocked = success
                self.message = success ? "Unlocked" : "Authentication cancelled or failed. Try again."
            }
        }
    }
}

struct CalendarRow: Codable, Identifiable {
    let id: String, title: String, start: Date, end: Date, allDay: Bool, calendar: String
}
struct CalendarSnapshot: Codable { let version: Int; let events: [CalendarRow] }
@MainActor final class CalendarReader: ObservableObject {
    private let store = EKEventStore()
    @Published private(set) var rows: [CalendarRow] = []
    @Published private(set) var status = "Grant calendar read access to load events."
    @Published private(set) var permitted = false
    func authorize() async {
        do { permitted = try await store.requestFullAccessToEvents(); refresh() }
        catch { status = "Calendar access failed."; permitted = false; rows = [] }
    }
    func refresh() {
        permitted = EKEventStore.authorizationStatus(for: .event) == .fullAccess
        guard permitted else { rows = []; status = "Calendar permission not granted."; return }
        let cal = Calendar.current, start = cal.startOfDay(for: Date())
        let end = cal.date(byAdding: .day, value: 30, to: start)!
        let events = store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil))
        var seen = Set<String>()
        rows = events.sorted { $0.startDate < $1.startDate }.compactMap { event in
            guard let base = event.eventIdentifier, let start = event.startDate, let end = event.endDate else { return nil }
            let id = base + "|" + String(start.timeIntervalSince1970)
            guard seen.insert(id).inserted else { return nil }
            return CalendarRow(id: id, title: event.title ?? "Untitled", start: start, end: end, allDay: event.isAllDay, calendar: event.calendar.title)
        }.prefix(2000).map { $0 }
        status = "Read-only • next 30 days • \(rows.count) events"
    }
    func export() throws -> Data {
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(CalendarSnapshot(version: 1, events: rows))
    }
}
struct NativeCalendarView: View {
    @Environment(\.scenePhase) private var phase
    @StateObject private var reader = CalendarReader()
    @State private var doc = JSONExport(data: Data())
    @State private var showing = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text(reader.status)
                    Button("Grant calendar access") { Task { await reader.authorize() } }
                    Button("Refresh") { reader.refresh() }
                    Button("Export snapshot for browser Planner") {
                        if let data = try? reader.export() { doc = JSONExport(data: data); showing = true }
                    }.disabled(!reader.permitted)
                    Text("No events are changed. Exports are unencrypted files; delete after import.").font(.caption)
                }
                ForEach(reader.rows) { row in
                    VStack(alignment: .leading) {
                        Text(row.title)
                        Text(row.allDay ? "All day · " + row.calendar : row.start.formatted(date: .abbreviated, time: .shortened) + " · " + row.calendar).font(.caption)
                    }
                }
            }.navigationTitle("Live calendar")
            .onAppear { reader.refresh() }
            .onChange(of: phase) { _, p in if p == .active { reader.refresh() } }
            .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in reader.refresh() }
            .fileExporter(isPresented: $showing, document: doc, contentType: .json, defaultFilename: "compass-calendar") { _ in }
        }
    }
}

struct PlaceRule: Codable, Identifiable {
    let id: UUID, label: String, latitude: Double, longitude: Double, radius: Double, arrival: Bool
}
@MainActor final class RegionReminders: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published private(set) var rules: [PlaceRule] = []
    @Published private(set) var status = "Location is off until you grant permission."
    @Published private(set) var current: CLLocationCoordinate2D?
    private let manager = CLLocationManager()
    private var file: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("CompassRegions.json")
    }
    override init() {
        super.init()
        if let data = try? Data(contentsOf: file), let saved = try? JSONDecoder().decode([PlaceRule].self, from: data) { rules = saved }
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }
    private func save(_ next: [PlaceRule]) throws {
        try FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder().encode(next).write(to: file, options: [.atomic, .completeFileProtection])
        rules = next
    }
    func requestLocationPermission() {
        switch manager.authorizationStatus {
        case .notDetermined: manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse: manager.requestAlwaysAuthorization()
        case .authorizedAlways: status = "Always location permission granted."
        default: status = "Review Compass location permissions in Settings."
        }
    }
    func requestNotifications() async {
        do { let granted = try await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]); status = granted ? "Notifications permitted." : "Notifications denied." }
        catch { status = "Notification permission unavailable." }
    }
    func locate() {
        guard [.authorizedAlways, .authorizedWhenInUse].contains(manager.authorizationStatus) else { status = "Grant location permission first."; return }
        manager.requestLocation()
    }
    func add(label: String, lat: Double, lon: Double, radius: Double, arrival: Bool) async {
        guard manager.authorizationStatus == .authorizedAlways, CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) else { status = "Always location access and region monitoring are required."; return }
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        guard [.authorized, .provisional].contains(settings.authorizationStatus) else { status = "Grant notification permission first."; return }
        let center = CLLocationCoordinate2D(latitude: lat, longitude: lon)
        guard CLLocationCoordinate2DIsValid(center), radius.isFinite, radius >= 100, radius <= min(1000, manager.maximumRegionMonitoringDistance), !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, rules.count < 20, manager.monitoredRegions.count < 20 else { status = "Invalid region or region limit reached."; return }
        let rule = PlaceRule(id: UUID(), label: String(label.prefix(80)), latitude: lat, longitude: lon, radius: radius, arrival: arrival)
        do { try save(rules + [rule]) } catch { status = "Could not save rule securely."; return }
        let region = CLCircularRegion(center: center, radius: radius, identifier: "compass." + rule.id.uuidString)
        region.notifyOnEntry = arrival; region.notifyOnExit = !arrival
        manager.startMonitoring(for: region); status = "Registering region with iOS…"
    }
    func remove(_ rule: PlaceRule) {
        do { try save(rules.filter { $0.id != rule.id }) } catch { status = "Could not remove saved rule."; return }
        for region in manager.monitoredRegions where region.identifier == "compass." + rule.id.uuidString { manager.stopMonitoring(for: region) }
        status = "Region removed."
    }
    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        if manager.authorizationStatus == .authorizedAlways { status = "Always location permission granted." }
        else if manager.authorizationStatus == .authorizedWhenInUse { status = "Tap location permission again to request Always access." }
        else if manager.authorizationStatus == .denied || manager.authorizationStatus == .restricted { current = nil; status = "Location access unavailable." }
    }
    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) { current = locations.last?.coordinate; status = "Location captured locally." }
    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) { status = "Location unavailable." }
    func locationManager(_ manager: CLLocationManager, didStartMonitoringFor region: CLRegion) { status = "Region registered. Delivery depends on iOS." }
    func locationManager(_ manager: CLLocationManager, monitoringDidFailFor region: CLRegion?, withError error: Error) { status = "iOS could not monitor this region. Remove and retry." }
    func locationManager(_ manager: CLLocationManager, didEnterRegion region: CLRegion) { notify(region, arrival: true) }
    func locationManager(_ manager: CLLocationManager, didExitRegion region: CLRegion) { notify(region, arrival: false) }
    private func notify(_ region: CLRegion, arrival: Bool) {
        // Region IDs contain no address or title. Do not expose private details on lock screen.
        guard region.identifier.hasPrefix("compass."), manager.authorizationStatus == .authorizedAlways else { return }
        let content = UNMutableNotificationContent()
        content.title = "Compass"; content.body = "A location reminder is ready."; content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil))
    }
}
struct PlacesView: View {
    @ObservedObject var model: RegionReminders
    @State private var label = "", lat = "", lon = "", radius = "200", arrival = true
    var body: some View {
        NavigationStack {
            Form {
                Section("Permissions") {
                    Text(model.status)
                    Button("Request location permission") { model.requestLocationPermission() }
                    Button("Allow notifications") { Task { await model.requestNotifications() } }
                    Button("Use current location") { model.locate() }
                    Text("Coordinates remain on this iPhone. Background region monitoring requires Always access and is best effort.").font(.caption)
                }
                Section("New reminder") {
                    TextField("Private reminder label", text: $label)
                    TextField("Latitude", text: $lat).keyboardType(.numbersAndPunctuation)
                    TextField("Longitude", text: $lon).keyboardType(.numbersAndPunctuation)
                    TextField("Radius in meters (100–1000)", text: $radius).keyboardType(.numberPad)
                    Picker("Trigger", selection: $arrival) { Text("Arrival").tag(true); Text("Departure").tag(false) }
                    Button("Register region") {
                        guard let a = Double(lat), let b = Double(lon), let r = Double(radius) else { return }
                        Task { await model.add(label: label, lat: a, lon: b, radius: r, arrival: arrival) }
                    }
                }
                Section("Saved regions") {
                    ForEach(model.rules) { rule in
                        VStack(alignment: .leading) {
                            Text(rule.label)
                            Text((rule.arrival ? "Arrival" : "Departure") + " · \(Int(rule.radius)) m").font(.caption)
                            Button("Remove", role: .destructive) { model.remove(rule) }
                        }
                    }
                }
            }.navigationTitle("Location reminders")
            .onChange(of: model.current?.latitude) { _, _ in
                if let c = model.current { lat = String(c.latitude); lon = String(c.longitude) }
            }
        }
    }
}

struct CompassWebView: UIViewRepresentable {
    private static let appURL = URL(string: "https://7y4ggpgf49-sys.github.io/compass-life-zero./")!
    func makeCoordinator() -> Coordinator { Coordinator() }
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        let view = WKWebView(frame: .zero, configuration: configuration)
        view.navigationDelegate = context.coordinator
        view.load(URLRequest(url: Self.appURL))
        return view
    }
    func updateUIView(_ view: WKWebView, context: Context) {}
    static func dismantleUIView(_ view: WKWebView, coordinator: Coordinator) {
        view.stopLoading()
        view.navigationDelegate = nil
    }
    final class Coordinator: NSObject, WKNavigationDelegate {
        func webView(_ view: WKWebView, decidePolicyFor action: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let url = action.request.url else { decisionHandler(.cancel); return }
            let home = CompassWebView.appURL
            if url.scheme == "https", url.host == home.host, url.path.hasPrefix(home.path) {
                decisionHandler(.allow)
            } else {
                decisionHandler(.cancel)
                if action.navigationType == .linkActivated, url.scheme == "https" { UIApplication.shared.open(url) }
            }
        }
    }
}


// System-owned local notifications; no server, private vault access or background AI.
struct NativeReminderView: View {
    @State private var when = Date().addingTimeInterval(300)
    @State private var message = "Choose a future time for a generic Compass alert."
    @State private var pending: [UNNotificationRequest] = []
    @State private var busy = false
    private let prefix = "compass.native.reminder."
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Native reminders").font(.largeTitle.bold())
            Text("These generic notifications are managed by iOS even when the companion is closed. They do not synchronize with the browser vault.")
            DatePicker("Alert time", selection: $when, in: Date()..., displayedComponents: [.date, .hourAndMinute])
            Button("Schedule local notification") {
                busy = true
                Task { @MainActor in
                    defer { busy = false }
                    do {
                        let center = UNUserNotificationCenter.current()
                        guard try await center.requestAuthorization(options: [.alert, .sound]) else {
                            message = "Notification permission was not granted."; return
                        }
                        let delay = when.timeIntervalSinceNow
                        guard delay >= 5, delay <= 31 * 86400 else {
                            message = "Choose a time between 5 seconds and 31 days from now."; return
                        }
                        let jobs = await center.pendingNotificationRequests()
                        guard jobs.filter({ $0.identifier.hasPrefix(prefix) }).count < 20 else {
                            message = "Remove an existing reminder first."; return
                        }
                        let content = UNMutableNotificationContent()
                        content.title = "Compass"
                        content.body = "Your scheduled Compass reminder is ready."
                        content.sound = .default
                        let request = UNNotificationRequest(identifier: prefix + UUID().uuidString, content: content,
                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: delay, repeats: false))
                        try await center.add(request)
                        message = "Notification registered with iOS. Delivery depends on system settings."
                        await refresh()
                    } catch { message = "Notification could not be registered." }
                }
            }.buttonStyle(.borderedProminent).disabled(busy)
            Text(message).font(.footnote)
            Button("Refresh pending alerts") { Task { await refresh() } }.disabled(busy)
            List(pending, id: \.identifier) { job in
                HStack {
                    Text((job.trigger as? UNTimeIntervalNotificationTrigger)?.nextTriggerDate()?.formatted(date: .abbreviated, time: .shortened) ?? "Scheduled")
                    Spacer()
                    Button("Cancel") {
                        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [job.identifier])
                        Task { await refresh() }
                    }.buttonStyle(.borderless)
                }
            }.listStyle(.plain)
        }.padding().task { await refresh() }
    }
    @MainActor private func refresh() async {
        pending = await UNUserNotificationCenter.current().pendingNotificationRequests()
            .filter { $0.identifier.hasPrefix(prefix) }
    }
}


// PDFKit text extraction on the authenticated device. No network or OCR.
struct NativePDFView: View {
    @State private var importing = false
    @State private var exporting = false
    @State private var preview = ""
    @State private var message = "Select a text-based PDF up to 15 MB."
    @State private var busy = false
    @State private var output = NativeTextExport(text: "")
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Private PDF reader").font(.largeTitle.bold())
            Text("Extract text from up to 100 pages locally. Scanned images are not recognized. Nothing is uploaded. Exported text is not encrypted by Compass.")
            Button("Choose PDF") { importing = true }.buttonStyle(.borderedProminent).disabled(busy)
            Text(message).font(.footnote)
            if !preview.isEmpty {
                ScrollView { Text(preview).font(.body).frame(maxWidth: .infinity, alignment: .leading) }
                Button("Export extracted text") {
                    output = NativeTextExport(text: preview)
                    exporting = true
                }.disabled(busy)
                Button("Clear preview") { preview = ""; output = NativeTextExport(text: "") }
            }
        }.padding()
        .fileImporter(isPresented: $importing, allowedContentTypes: [.pdf]) { result in
            do {
                let url = try result.get()
                busy = true
                defer { busy = false }
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let values = try url.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
                guard values.isRegularFile == true, let size = values.fileSize, size <= 15 * 1024 * 1024,
                      let doc = PDFDocument(url: url), !doc.isLocked else {
                    message = "Unsupported, locked or oversized PDF."; return
                }
                var text = ""
                for i in 0..<min(doc.pageCount, 100) {
                    guard text.count < 120_000 else { break }
                    if let page = doc.page(at: i), let body = page.string, !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        text += "Page \(i + 1)\n" + String(body.prefix(max(0, 120_000 - text.count))) + "\n\n"
                    }
                }
                preview = String(text.prefix(120_000))
                message = preview.isEmpty ? "No extractable text. Scanned PDFs require separate OCR." : "Text extracted locally. Page and character limits apply."
            } catch { message = "PDF could not be read." }
        }
        .fileExporter(isPresented: $exporting, document: output, contentType: .plainText, defaultFilename: "compass-pdf-text") { result in
            switch result {
            case .success: message = "Text exported. Import the TXT in Compass Document workspace."
            case .failure: message = "Export was cancelled or failed."
            }
        }
    }
}

struct NativeTextExport: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws {
        text = String(decoding: configuration.file.regularFileContents ?? Data(), as: UTF8.self)
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
