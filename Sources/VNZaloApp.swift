import SwiftUI
import WebKit

@main
struct VNZaloApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

struct ContentView: View {
    @StateObject private var store = WebViewStore()
    @State private var useDesktopUA = true

    private let targetURL = URL(string: "https://chat.zalo.me")!

    var body: some View {
        NavigationStack {
            ZaloWebView(url: targetURL, store: store)
                .ignoresSafeArea(.container, edges: .bottom)
                .navigationTitle("vnzalo")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItemGroup(placement: .topBarLeading) {
                        Button {
                            store.webView.goBack()
                        } label: {
                            Image(systemName: "chevron.left")
                        }
                        .disabled(!store.canGoBack)

                        Button {
                            store.webView.goForward()
                        } label: {
                            Image(systemName: "chevron.right")
                        }
                        .disabled(!store.canGoForward)
                    }

                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Button {
                            useDesktopUA.toggle()
                            store.applyUserAgent(desktop: useDesktopUA)
                            store.webView.reload()
                        } label: {
                            Image(systemName: useDesktopUA ? "desktopcomputer" : "iphone")
                        }

                        Button {
                            store.webView.reload()
                        } label: {
                            Image(systemName: "arrow.clockwise")
                        }
                    }
                }
        }
    }
}

final class WebViewStore: ObservableObject {
    @Published var canGoBack = false
    @Published var canGoForward = false

    let webView: WKWebView

    private let desktopUA =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
    private let mobileUA =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_6 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.6 Mobile/15E148 Safari/604.1"

    init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []

        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        config.defaultWebpagePreferences = prefs

        self.webView = WKWebView(frame: .zero, configuration: config)
        self.webView.allowsBackForwardNavigationGestures = true
        applyUserAgent(desktop: true)
    }

    func applyUserAgent(desktop: Bool) {
        webView.customUserAgent = desktop ? desktopUA : mobileUA
    }
}

struct ZaloWebView: UIViewRepresentable {
    let url: URL
    @ObservedObject var store: WebViewStore

    func makeCoordinator() -> Coordinator {
        Coordinator(store: store)
    }

    func makeUIView(context: Context) -> WKWebView {
        let wv = store.webView
        wv.navigationDelegate = context.coordinator
        wv.uiDelegate = context.coordinator
        if wv.url == nil {
            wv.load(URLRequest(url: url))
        }
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let store: WebViewStore

        init(store: WebViewStore) {
            self.store = store
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            store.canGoBack = webView.canGoBack
            store.canGoForward = webView.canGoForward
        }

        func webView(
            _ webView: WKWebView,
            createWebViewWith configuration: WKWebViewConfiguration,
            for navigationAction: WKNavigationAction,
            windowFeatures: WKWindowFeatures
        ) -> WKWebView? {
            if navigationAction.targetFrame == nil, let reqURL = navigationAction.request.url {
                webView.load(URLRequest(url: reqURL))
            }
            return nil
        }

        func webView(
            _ webView: WKWebView,
            requestMediaCapturePermissionFor origin: WKSecurityOrigin,
            initiatedByFrame frame: WKFrameInfo,
            type: WKMediaCaptureType,
            decisionHandler: @escaping (WKPermissionDecision) -> Void
        ) {
            decisionHandler(.grant)
        }
    }
}
