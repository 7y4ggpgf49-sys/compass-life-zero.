import SwiftUI

struct CompassNativePreferencesView: View {
    @AppStorage("compass.native.appearance") private var appearance = "System"
    @AppStorage("compass.native.haptics") private var haptics = true
    @AppStorage("compass.native.showSensitivePreviews") private var showSensitivePreviews = false
    @AppStorage("compass.native.confirmDestructive") private var confirmDestructive = true
    @AppStorage("compass.native.defaultWorkspace") private var defaultWorkspace = "planning"
    @AppStorage("compass.native.launchDashboard") private var launchDashboard = true

    var body: some View {
        Form {
            Section("Appearance") {
                Picker("Color scheme", selection: $appearance) {
                    Text("System").tag("System")
                    Text("Dark").tag("Dark")
                    Text("Light").tag("Light")
                }
                Text("The selected scheme is saved locally. System follows your iPhone setting.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Interaction") {
                Toggle("Haptic feedback preference", isOn: $haptics)
                Toggle("Ask before destructive actions", isOn: $confirmDestructive)
                Text("These preferences are stored on this device. Individual screens still enforce their own safety confirmations.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Privacy") {
                Toggle("Show sensitive record previews", isOn: $showSensitivePreviews)
                Text("Off by default. This preference is available to native screens as a privacy setting. Existing record previews are not automatically hidden until each screen adopts the setting.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            Section("Startup") {
                Toggle("Open Command Center first", isOn: $launchDashboard)
                Picker("Preferred workspace", selection: $defaultWorkspace) {
                    ForEach(CompassModuleCatalog.all) { Text($0.name).tag($0.id) }
                }
            }
            Section("Device controls") {
                LabeledContent("App storage", value: "Local SwiftData")
                LabeledContent("Network policy", value: "Per-feature approval")
                LabeledContent("Native web view", value: "Not used")
                LabeledContent("Cloud sync", value: "Not configured")
            }
        }
        .navigationTitle("Preferences")
        .preferredColorScheme(appearance == "System" ? nil : (appearance == "Dark" ? .dark : .light))
    }
}
