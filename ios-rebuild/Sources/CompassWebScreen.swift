import SwiftUI
import WebKit

struct CompassWebScreen: View {
    var body: some View {
        NavigationStack {
            CompassWebView()
                .navigationTitle("Compass")
                .navigationBarTitleDisplayMode(.inline)
                .ignoresSafeArea(edges: .bottom)
        }
    }
}

private struct CompassWebView: UIViewRepresentable {
    func makeUIView(context: Context) -> WKWebView {
        let configuration = WKWebViewConfiguration()
        configuration.websiteDataStore = .default()
        let webView = WKWebView(frame: .zero, configuration: configuration)
        webView.isInspectable = false
        webView.allowsBackForwardNavigationGestures = true
        if let url = URL(string: "https://7y4ggpgf49-sys.github.io/compass-life-zero./") {
            webView.load(URLRequest(url: url, cachePolicy: .useProtocolCachePolicy,
                                    timeoutInterval: 25))
        }
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {}
}
