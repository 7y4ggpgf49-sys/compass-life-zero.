import Foundation

/// Public web addresses are navigation hints only. No free text, record IDs,
/// actions, return URLs, or authority cross the association boundary.
struct UniversalLink: Identifiable, Equatable, Sendable {
    let id = UUID()
    let destination: CompassDestination

    static let paths: [String: CompassDestination] = [
        "/open/today": .today, "/open/life": .life, "/open/friday": .friday,
        "/open/missions": .missions, "/open/search": .search, "/open/planner": .planner,
        "/open/settings": .settings, "/open/profile": .profile, "/open/inbox": .inbox
    ]

    init?(webpage: URL?, host: String?) {
        guard let webpage, let host, host.utf8.count <= 253,
              !host.isEmpty, host == host.lowercased(),
              host.range(of: #"^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,63}$"#,
                         options:.regularExpression) != nil,
              let parsed = URLComponents(url:webpage,resolvingAgainstBaseURL:false),
              parsed.host == host, let route = Self.paths[parsed.percentEncodedPath],
              webpage.absoluteString == "https://" + host + parsed.percentEncodedPath else { return nil }
        destination = route
    }
}

#if os(iOS)
import SwiftUI

private struct PendingUniversalLink: EnvironmentKey {
    static var defaultValue: Binding<UniversalLink?> { .constant(nil) }
}

extension EnvironmentValues {
    var pendingUniversalLink: Binding<UniversalLink?> {
        get { self[PendingUniversalLink.self] }
        set { self[PendingUniversalLink.self] = newValue }
    }
}

/// Keep a cold-launch route in this window's memory while RootView authenticates.
/// The unlocked tab host alone can consume it. Never persist a URL in defaults.
struct UniversalLinkReceiver: ViewModifier {
    @State private var pending: UniversalLink?
    func body(content: Content) -> some View {
        content
            .environment(\.pendingUniversalLink, $pending)
            .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                let host = Bundle.main.object(forInfoDictionaryKey:"CompassLinkHost") as? String
                if pending == nil { pending = UniversalLink(webpage:activity.webpageURL,host:host) }
            }
    }
}
#endif
