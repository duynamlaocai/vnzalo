import SafariServices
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

enum AppTab: Hashable {
    case chat
    case settings
}

struct ContentView: View {
    @StateObject private var store = WebViewStore()
    @State private var selectedTab: AppTab = .chat
    @State private var showSafariSheet = false
    @AppStorage("desktopMode") private var desktopMode = true

    var body: some View {
        TabView(selection: $selectedTab) {
            ZStack {
                ZaloWebView(store: store)
                    .ignoresSafeArea(.container, edges: [.top])

                if store.isLoading {
                    ProgressView()
                        .controlSize(.large)
                        .padding(16)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                }

                if let error = store.errorMessage {
                    VStack(spacing: 12) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.system(size: 36))
                            .foregroundStyle(.secondary)
                        Text("Không tải được giao diện")
                            .font(.headline)
                        Text(error)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        HStack(spacing: 12) {
                            Button("Thử lại") {
                                store.reloadOrHome()
                            }
                            .buttonStyle(.borderedProminent)

                            Button("Mở Safari tích hợp") {
                                showSafariSheet = true
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    .padding(24)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
                    .padding()
                }
            }
            .tabItem {
                Label("Tin nhắn", systemImage: "message.fill")
            }
            .tag(AppTab.chat)

            SettingsView(
                store: store,
                desktopMode: $desktopMode,
                onOpenChat: { selectedTab = .chat },
                onOpenSafari: { showSafariSheet = true }
            )
            .tabItem {
                Label("Cài đặt", systemImage: "gearshape.fill")
            }
            .tag(AppTab.settings)
        }
        .tint(Color(red: 0.0, green: 0.41, blue: 1.0))
        .onAppear {
            store.loadInitialIfNeeded(desktop: desktopMode)
        }
        .fullScreenCover(isPresented: $showSafariSheet) {
            SafariView(url: store.chatURL)
                .ignoresSafeArea()
        }
    }
}

struct SafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let config = SFSafariViewController.Configuration()
        config.entersReaderIfAvailable = false
        config.barCollapsingEnabled = true
        let vc = SFSafariViewController(url: url, configuration: config)
        vc.dismissButtonStyle = .close
        return vc
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) {}
}

struct SettingsView: View {
    @ObservedObject var store: WebViewStore
    @Binding var desktopMode: Bool
    let onOpenChat: () -> Void
    let onOpenSafari: () -> Void
    @State private var clearedAlert = false

    var body: some View {
        NavigationStack {
            List {
                Section("Trình duyệt chuẩn (khuyên dùng nếu web trắng/kẹt QR)") {
                    Button("Mở bằng Safari tích hợp (chuẩn 100%)") {
                        onOpenSafari()
                    }
                }

                Section("Phiên bản & Giao diện") {
                    Toggle("Chế độ giao diện Desktop (khuyên dùng)", isOn: $desktopMode)
                        .onChange(of: desktopMode) { newValue in
                            store.reloadWithMode(desktop: newValue)
                        }

                    Button("Mở Zalo Web Chat (chat.zalo.me)") {
                        store.loadChatPage(desktop: desktopMode)
                        onOpenChat()
                    }

                    Button("Mở trang đăng nhập tài khoản") {
                        store.loadLoginPage(desktop: desktopMode)
                        onOpenChat()
                    }

                    Button("Tải lại trang hiện tại") {
                        store.reloadOrHome()
                        onOpenChat()
                    }
                }

                Section("Tài khoản & Dữ liệu") {
                    Button("Đăng xuất & Xóa toàn bộ cookie", role: .destructive) {
                        store.clearSessionAndReload(desktop: desktopMode)
                        clearedAlert = true
                    }
                }

                Section("Trạng thái") {
                    LabeledContent("URL hiện tại", value: store.currentURLString)
                        .font(.caption)
                    LabeledContent("Lịch sử điều hướng", value: store.lastRedirectNote)
                        .font(.caption)
                }
            }
            .navigationTitle("vnzalo")
            .alert("Đã xóa phiên đăng nhập", isPresented: $clearedAlert) {
                Button("OK") {
                    onOpenChat()
                }
            }
        }
    }
}

@MainActor
final class WebViewStore: ObservableObject {
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var currentURLString = "https://chat.zalo.me/"
    @Published var lastRedirectNote = "-"
    var desktopMode = true
    var redirectGuardCount = 0

    let webView: WKWebView
    private var hasLoadedOnce = false

    let chatURL = URL(string: "https://chat.zalo.me/")!
    let loginURL = URL(string: "https://id.zalo.me/account/login?continue=https%3A%2F%2Fchat.zalo.me%2F")!

    private static let desktopViewportEndJS = """
    (function() {
      try {
        var host = location.hostname || '';
        if (host.indexOf('chat.zalo.me') !== -1) {
          var meta = document.querySelector('meta[name="viewport"]');
          if (!meta) {
            meta = document.createElement('meta');
            meta.name = 'viewport';
            document.head.appendChild(meta);
          }
          meta.content = 'width=1024';
        }
      } catch (e) {}
    })();
    """

    init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .default()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        config.preferences.javaScriptCanOpenWindowsAutomatically = true

        let ucc = WKUserContentController()
        ucc.addUserScript(WKUserScript(
            source: Self.desktopViewportEndJS,
            injectionTime: .atDocumentEnd,
            forMainFrameOnly: true
        ))
        config.userContentController = ucc

        let prefs = WKWebpagePreferences()
        prefs.allowsContentJavaScript = true
        prefs.preferredContentMode = .desktop
        config.defaultWebpagePreferences = prefs

        self.webView = WKWebView(frame: .zero, configuration: config)
        self.webView.allowsBackForwardNavigationGestures = true
        self.webView.scrollView.contentInsetAdjustmentBehavior = .automatic
    }

    func loadInitialIfNeeded(desktop: Bool) {
        guard !hasLoadedOnce else { return }
        hasLoadedOnce = true
        redirectGuardCount = 0
        applyMode(desktop: desktop)
        load(url: chatURL)
    }

    func reloadWithMode(desktop: Bool) {
        redirectGuardCount = 0
        applyMode(desktop: desktop)
        load(url: chatURL)
    }

    func loadChatPage(desktop: Bool) {
        redirectGuardCount = 0
        applyMode(desktop: desktop)
        load(url: chatURL)
    }

    func loadLoginPage(desktop: Bool) {
        redirectGuardCount = 0
        applyMode(desktop: desktop)
        load(url: loginURL)
    }

    func reloadOrHome() {
        errorMessage = nil
        redirectGuardCount = 0
        if webView.url != nil {
            webView.reload()
        } else {
            load(url: chatURL)
        }
    }

    func clearSessionAndReload(desktop: Bool) {
        redirectGuardCount = 0
        let dataStore = webView.configuration.websiteDataStore
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        dataStore.fetchDataRecords(ofTypes: types) { [weak self] records in
            dataStore.removeData(ofTypes: types, for: records) {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.applyMode(desktop: desktop)
                    self.load(url: self.loginURL)
                }
            }
        }
    }

    private func applyMode(desktop: Bool) {
        desktopMode = desktop
        webView.customUserAgent = desktop
            ? "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
            : nil
    }

    private func load(url: URL) {
        errorMessage = nil
        isLoading = true
        currentURLString = url.absoluteString
        webView.load(URLRequest(url: url))
    }
}

struct ZaloWebView: UIViewRepresentable {
    @ObservedObject var store: WebViewStore

    func makeCoordinator() -> Coordinator {
        Coordinator(store: store)
    }

    func makeUIView(context: Context) -> WKWebView {
        let wv = store.webView
        wv.navigationDelegate = context.coordinator
        wv.uiDelegate = context.coordinator
        return wv
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        private let store: WebViewStore

        init(store: WebViewStore) {
            self.store = store
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            Task { @MainActor in
                store.isLoading = true
                store.errorMessage = nil
                if let url = webView.url?.absoluteString {
                    store.currentURLString = url
                }
            }
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            Task { @MainActor in
                store.isLoading = false
                if let url = webView.url?.absoluteString {
                    store.currentURLString = url
                }
            }
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            handleError(error)
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            handleError(error)
        }

        func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
            Task { @MainActor in
                store.isLoading = false
                webView.reload()
            }
        }

        func webView(
            _ webView: WKWebView,
            decidePolicyFor navigationAction: WKNavigationAction,
            preferences: WKWebpagePreferences,
            decisionHandler: @escaping (WKNavigationActionPolicy, WKWebpagePreferences) -> Void
        ) {
            preferences.allowsContentJavaScript = true
            preferences.preferredContentMode = store.desktopMode ? .desktop : .mobile

            guard let url = navigationAction.request.url, let scheme = url.scheme?.lowercased() else {
                decisionHandler(.allow, preferences)
                return
            }

            if scheme != "http" && scheme != "https" && scheme != "about" && scheme != "blob" && scheme != "data" {
                decisionHandler(.cancel, preferences)
                return
            }

            if store.desktopMode, url.host?.lowercased() == "zalo.me" {
                let path = url.path.lowercased()
                if path == "" || path == "/" || path == "/vi" || path == "/vi/" || path == "/pc" || path == "/pc/" {
                    Task { @MainActor in
                        store.lastRedirectNote = "Blocked redirect: \(url.absoluteString)"
                    }
                    if store.redirectGuardCount < 1 {
                        store.redirectGuardCount += 1
                        decisionHandler(.cancel, preferences)
                        Task { @MainActor in
                            store.webView.load(URLRequest(url: store.chatURL))
                        }
                        return
                    }
                }
            }

            decisionHandler(.allow, preferences)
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

        private func handleError(_ error: Error) {
            let nsError = error as NSError
            if (nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled)
                || (nsError.domain == "WebKitErrorDomain" && nsError.code == 102) {
                return
            }
            Task { @MainActor in
                store.isLoading = false
                store.errorMessage = error.localizedDescription
            }
        }
    }
}
