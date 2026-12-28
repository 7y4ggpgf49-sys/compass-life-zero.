import SwiftUI

struct CompassSecurityCenterView: View {
    @State private var refreshed = Date.now

    private var securityReport: String {
        [
            "COMPASS NATIVE SECURITY SNAPSHOT",
            "Generated: \(refreshed.formatted(date: .long, time: .shortened))",
            "App version: \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "Unknown")",
            "Build: \(Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "Unknown")",
            "Credential storage: iOS Keychain, device-only accessibility",
            "Private notes: AES-GCM encrypted, key protected by device authentication",
            "Encrypted backups: passphrase-derived key, PBKDF2-HMAC-SHA256 and AES-GCM",
            "Network: HTTPS-only validation, redirects blocked, bounded responses",
            "Local records: SwiftData on device",
            "",
            "LIMITATIONS",
            "This is an app configuration summary, not a penetration test or independent security certification.",
            "Custom provider hostnames are syntax-checked. DNS resolution and provider infrastructure are outside this local check.",
            "A SHA-256 digest detects accidental archive changes but does not authenticate an unencrypted archive.",
            "Cloud sync and encrypted cloud backup are not configured."
        ].joined(separator: "\n")
    }

    var body: some View {
        List {
            Section("Local protection") {
                Label("Provider credentials stored in iOS Keychain", systemImage: "checkmark.shield")
                Label("Private notes encrypted with AES-GCM", systemImage: "lock.shield")
                Label("Passphrase-encrypted archive export and import", systemImage: "doc.badge.gearshape")
                Label("Sensitive record previews hidden by default", systemImage: "eye.slash")
                Label("Destructive actions request confirmation", systemImage: "trash.slash")
            }
            Section("Network controls") {
                Label("HTTPS endpoints only", systemImage: "lock")
                Label("Automatic redirects blocked for AI and Research", systemImage: "arrow.turn.up.right")
                Label("Response and prompt sizes bounded", systemImage: "speedometer")
                Text("Host checks reject local names and common non-public IPv4 ranges. DNS rebinding and a hostname resolving to a private address require independent network-layer testing.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Review and export") {
                Button("Refresh security snapshot") { refreshed = .now }
                ShareLink(item: securityReport) {
                    Label("Share security configuration snapshot", systemImage: "square.and.arrow.up")
                }
                Text("The snapshot contains app configuration statements only. It excludes record contents, account identifiers, API keys, private notes and file names.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
            Section("Independent review") {
                Text("Before public distribution, have an independent reviewer inspect network resolution, Keychain behavior, encrypted backup recovery, deletion guarantees, permissions, data-at-rest protection and release entitlements.")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Security & privacy")
    }
}
