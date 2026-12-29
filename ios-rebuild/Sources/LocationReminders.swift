import SwiftUI
import Combine
import CoreLocation
import UserNotifications

@MainActor
final class ReminderLocation: NSObject, ObservableObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    @Published private(set) var access: CLAuthorizationStatus = .notDetermined
    @Published private(set) var precise = false
    @Published private(set) var locating = false
    @Published var latitude = ""
    @Published var longitude = ""
    @Published var message = ""

    override init() {
        super.init()
        manager.delegate = self
        refresh()
    }

    var permitted: Bool { access == .authorizedAlways || access == .authorizedWhenInUse }
    var label: String {
        if permitted { return precise ? "Precise" : "Approximate" }
        return access == .notDetermined ? "Not requested" : "Denied or restricted"
    }
    var maximumRadius: CLLocationDistance { manager.maximumRegionMonitoringDistance }

    func refresh() {
        access = manager.authorizationStatus
        precise = manager.accuracyAuthorization == .fullAccuracy
        if !permitted { locating = false }
    }

    func requestPrecision() async {
        guard permitted,!precise else { return }
        do {
            try await manager.requestTemporaryFullAccuracyAuthorization(withPurposeKey:"ReminderRegion")
            refresh()
            message = precise ? "Precise location available." : "Enable Precise Location in iOS Settings for reliable region monitoring."
        } catch { message = "Unable to obtain precise location. Review iOS Settings." }
    }

    func authorize() { manager.requestWhenInUseAuthorization() }

    func useHere() {
        guard permitted, precise, !locating else { return }
        locating = true
        message = ""
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        manager.requestLocation()
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        Task { @MainActor in self.refresh() }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        let fix = locations.last
        Task { @MainActor in
            self.locating = false
            guard self.permitted, self.precise, let fix, fix.horizontalAccuracy.isFinite, fix.horizontalAccuracy >= 0,
                  abs(fix.timestamp.timeIntervalSinceNow) < 120 else {
                self.message = "No recent precise location. Retry outdoors or enter coordinates."
                return
            }
            self.latitude = String(fix.coordinate.latitude)
            self.longitude = String(fix.coordinate.longitude)
            self.message = "Estimated accuracy ±\(fix.horizontalAccuracy.rounded().formatted()) m. Check the center and radius."
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        let message = error.localizedDescription
        Task { @MainActor in self.locating = false; self.message = message }
    }
}

struct LocationReminders: View {
    @ObservedObject private var hub = AlertHub.shared
    private let prefix = "compass.place."
    @StateObject private var location = ReminderLocation()
    @Environment(\.scenePhase) private var phase
    @Environment(\.openURL) private var open
    @State private var notifications = UNAuthorizationStatus.notDetermined
    @State private var title = ""
    @AppStorage("saved.LocationReminders.radius") private var radius = 250
    @AppStorage("saved.LocationReminders.arrival") private var arrival = true
    @State private var recurring = false
    @State private var pending = [UNNotificationRequest]()
    @State private var busy = false
    @State private var confirm = false
    @State private var cancelling: UNNotificationRequest?
    private let center = UNUserNotificationCenter.current()

    private var ready: Bool {
        location.permitted && location.precise && notifications == .authorized &&
        CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self)
    }

    var body: some View {
        CompassForm {
            HStack(spacing:20) {
                ZStack {
                    Circle().fill(.blue.opacity(0.13))
                    Circle().stroke(.blue,style:StrokeStyle(lineWidth:2,dash:[4,4]))
                    Image(systemName:arrival ? "arrow.down.right.circle" : "arrow.up.left.circle").font(.title)
                }.frame(width:84,height:84).accessibilityHidden(true)
                VStack(alignment:.leading) {
                    Text(arrival ? "When I arrive" : "When I leave").font(.headline)
                    Text("\(radius) m radius")
                    Text(recurring ? "Every crossing" : "One alert").font(.caption)
                }
            }.padding().compassCard()
            Section {
                LabeledContent("Location", value: location.label)
                if !CLLocationManager.isMonitoringAvailable(for:CLCircularRegion.self) || location.access == .restricted {
                    Text("Check Screen Time restrictions and device management policies. Region monitoring may be unavailable.")
                } else if location.access == .denied {
                    Text("Check Settings → Privacy & Security → Location Services, then allow Compass access.")
                }
                if !location.message.isEmpty { Text(location.message).font(.caption) }
                if location.access == .notDetermined {
                    Button("Allow location while using Compass") { location.authorize() }
                }
                if location.permitted && !location.precise {
                    Text("Turn on Precise Location for region monitoring.")
                    Button("Request temporary precision") { Task { await location.requestPrecision() } }
                }
                if !CLLocationManager.isMonitoringAvailable(for: CLCircularRegion.self) {
                    Text("Region monitoring is unavailable on this device.")
                }
                if notifications == .notDetermined || notifications == .provisional {
                    Button("Allow notifications") { Task { await authorizeAlerts() } }
                } else {
                    LabeledContent("Notifications", value: notifications == .authorized ? "Allowed" : "Unavailable")
                }
                Button("Open iPhone settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { open(url) }
                }
            } footer: {
                Text("iOS monitors the region for this local alert. Compass requests a single position only when you select Use current location. No coordinates go to the Compass server.")
            }
            if ready {
                Section("Alert") {
                    TextField("Reminder visible in notifications", text: $title).guideField("Reminder visible in notifications",empty:title.isEmpty)
                    Picker("Notify on", selection: $arrival) {
                        Text("Arrival").tag(true)
                        Text("Departure").tag(false)
                    }.pickerStyle(.segmented)
                    Button("Use current location") { location.useHere() }
                    TextField("Latitude, e.g. 37.78", text: $location.latitude)
                        .keyboardType(.numbersAndPunctuation)
                    TextField("Longitude, e.g. -122.41", text: $location.longitude)
                        .keyboardType(.numbersAndPunctuation)
                    Stepper("Radius • \(radius) m", value: $radius, in: 100...5000, step: 50)
                    Toggle("Repeat on each crossing", isOn: $recurring)
                    Button("Review reminder") { confirm = true }
                        .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || title.count > 160)
                }.disabled(location.locating || busy)
            }
            if busy || location.locating { ProgressView() }
            if !location.message.isEmpty { Text(location.message).font(.callout) }
            Section {
                Button("Refresh pending reminders") { Task { await load() } }
                ForEach(hub.archive.places) { place in
                    VStack(alignment:.leading) {
                        Text(verbatim:place.title).bold()
                        Text((place.arrival ? "Arrival" : "Departure") + (place.recurring ? " • repeats" : " • once"))
                        Text(place.registered ? "Registered with iOS" : "Paused or awaiting delivery access").font(.caption)
                        Button("Cancel location alert",role:.destructive) { Task { await hub.cancel(place.id) } }
                    }
                }
                if pending.isEmpty && hub.archive.places.isEmpty { Text("No pending Compass location alerts.") }
                ForEach(pending, id: \.identifier) { request in
                    if let trigger = request.trigger as? UNLocationNotificationTrigger,
                       let region = trigger.region as? CLCircularRegion {
                        VStack(alignment: .leading) {
                            Text(request.content.body).bold()
                            Text((region.notifyOnEntry ? "Arrival" : "Departure") + (trigger.repeats ? " • repeats" : " • once"))
                            Text(String(format: "%.5f, %.5f • %.0f m", region.center.latitude, region.center.longitude, region.radius)).font(.caption)
                            Button("Cancel reminder", role: .destructive) { cancelling = request }
                        }
                    }
                }
            } footer: {
                Text("iOS can delay or suppress alerts depending on permissions, connectivity and system settings. Use a time reminder for important deadlines.")
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .pageIdentity("LocationReminders").navigationTitle("Location reminders")
        .task(id: phase) { if phase == .active { await load() } }
        .alert("Schedule local reminder?", isPresented: $confirm) {
            Button("Schedule") { Task { await schedule() } }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(title)\n\(arrival ? "Arrive" : "Leave") • \(location.latitude), \(location.longitude)\n\(radius) m • \(recurring ? "Repeating" : "Once")")
        }
        .confirmationDialog("Cancel this location reminder?", isPresented: Binding(
            get: { cancelling != nil }, set: { if !$0 { cancelling = nil } }
        ), titleVisibility: .visible, presenting: cancelling) { request in
            Button("Cancel reminder", role: .destructive) {
                center.removePendingNotificationRequests(withIdentifiers: [request.identifier])
                Task { await load() }
            }
            Button("Keep reminder", role: .cancel) {}
        } message: { request in Text(request.content.body) }
    }

    private func authorizeAlerts() async {
        do { _ = try await center.requestAuthorization(options: [.alert, .sound]) }
        catch { location.message = error.localizedDescription }
        await load()
    }

    private func load() async {
        location.refresh()
        notifications = await center.notificationSettings().authorizationStatus
        pending = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix(prefix) }
    }

    private func schedule() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        await load()
        guard ready, pending.count + hub.archive.places.count < 20 else {
            location.message = "Check access and keep fewer than 20 location reminders."
            return
        }
        guard let lat = Double(location.latitude.replacingOccurrences(of: ",", with: ".")),
              let lon = Double(location.longitude.replacingOccurrences(of: ",", with: ".")),
              lat.isFinite, lon.isFinite, (-90.0...90.0).contains(lat), (-180.0...180.0).contains(lon),
              Double(radius) <= location.maximumRadius else {
            location.message = "Enter valid coordinates and a supported radius."
            return
        }
        guard !pending.contains(where: { item in
            guard let trigger = item.trigger as? UNLocationNotificationTrigger,
                  let region = trigger.region as? CLCircularRegion else { return false }
            return item.content.body == title && region.center.latitude == lat &&
                region.center.longitude == lon && region.radius == Double(radius) &&
                region.notifyOnEntry == arrival && trigger.repeats == recurring
        }) else { location.message = "This reminder is already scheduled."; return }
        do {
            guard !hub.archive.places.contains(where:{ $0.title == title && $0.latitude == lat && $0.longitude == lon && $0.arrival == arrival && $0.radius == Double(radius) }) else {
                location.message = "This region is already saved."; return
            }
            try await hub.add(AlertRegion(id:"place."+UUID().uuidString,title:title,latitude:lat,longitude:lon,radius:Double(radius),arrival:arrival,recurring:recurring))
            location.message = "Registered with iOS."
            title = ""
        } catch { location.message = error.localizedDescription }
    }
}
