import SwiftUI
import WebKit

/// 彩云天气官方高清雷达动图页（支持降雨雷达 / 空气质量热力图 / 台风路径 / 过去与未来预测时间轴）
struct RadarMapView: View {
    let city: SavedCity

    @Environment(\.dismiss) private var dismiss
    @State private var isLoading: Bool = true
    @State private var loadError: String?
    @State private var reloadToken: UUID = UUID()

    private var radarURL: URL {
        // WGS-84 → GCJ-02 纠偏，使高德/彩云雷达地图定位精准落在真实街道
        let gcj = CoordinateConverter.wgs84ToGCJ02(latitude: city.latitude, longitude: city.longitude)
        let lon = String(format: "%.4f", gcj.longitude)
        let lat = String(format: "%.4f", gcj.latitude)
        return URL(string: "https://caiyunapp.com/wx_share/?#\(lon),\(lat)")!
    }

    var body: some View {
        NavigationStack {
            ZStack {
                CaiyunRadarWebView(
                    url: radarURL,
                    reloadToken: reloadToken,
                    isLoading: $isLoading,
                    loadError: $loadError
                )
                .ignoresSafeArea(edges: .bottom)

                if isLoading {
                    VStack(spacing: 12) {
                        ProgressView()
                            .scaleEffect(1.15)
                            .tint(.white)
                        Text("正在加载彩云雷达动图...")
                            .font(.subheadline)
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 16)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(.ultraThinMaterial)
                    )
                }

                if let loadError {
                    VStack(spacing: 12) {
                        Image(systemName: "wifi.exclamationmark")
                            .font(.title)
                            .foregroundStyle(.white)
                        Text(loadError)
                            .font(.footnote)
                            .foregroundStyle(.white)
                            .multilineTextAlignment(.center)
                        Button("重新加载") {
                            self.loadError = nil
                            self.reloadToken = UUID()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.teal)
                    }
                    .padding(20)
                    .background(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .fill(.ultraThinMaterial)
                    )
                    .padding(.horizontal, 28)
                }
            }
            .navigationTitle("\(city.name) · 彩云雷达")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        loadError = nil
                        reloadToken = UUID()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
        }
    }
}

struct CaiyunRadarWebView: UIViewRepresentable {
    let url: URL
    let reloadToken: UUID
    @Binding var isLoading: Bool
    @Binding var loadError: String?

    func makeCoordinator() -> Coordinator {
        Coordinator(isLoading: $isLoading, loadError: $loadError)
    }

    func makeUIView(context: Context) -> WKWebView {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true

        // 注入温和的页面净化脚本：隐藏外部下载引导/返回跳转按钮与广告容器，保持雷达动图纯净全屏
        let cleanupJS = """
        (function() {
            var style = document.createElement('style');
            style.textContent = `
                .rain-map-button[onclick="item(1)"],
                .map-logo,
                [id*="baidu"],
                [class*="download"],
                [class*="open-app"] {
                    display: none !important;
                }
                body, html {
                    overscroll-behavior: none;
                }
            `;
            (document.head || document.documentElement).appendChild(style);
        })();
        """
        let script = WKUserScript(source: cleanupJS, injectionTime: .atDocumentEnd, forMainFrameOnly: true)
        config.userContentController.addUserScript(script)

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = context.coordinator
        webView.uiDelegate = context.coordinator
        webView.isOpaque = false
        webView.backgroundColor = UIColor(red: 0.08, green: 0.12, blue: 0.18, alpha: 1.0)
        webView.scrollView.bounces = false
        webView.scrollView.contentInsetAdjustmentBehavior = .never
        webView.customUserAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

        context.coordinator.lastReloadToken = reloadToken
        context.coordinator.lastURL = url
        webView.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
        return webView
    }

    func updateUIView(_ webView: WKWebView, context: Context) {
        if context.coordinator.lastReloadToken != reloadToken || context.coordinator.lastURL != url {
            context.coordinator.lastReloadToken = reloadToken
            context.coordinator.lastURL = url
            DispatchQueue.main.async {
                self.isLoading = true
                self.loadError = nil
            }
            webView.load(URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 20))
        }
    }

    final class Coordinator: NSObject, WKNavigationDelegate, WKUIDelegate {
        @Binding var isLoading: Bool
        @Binding var loadError: String?
        var lastReloadToken: UUID?
        var lastURL: URL?

        init(isLoading: Binding<Bool>, loadError: Binding<String?>) {
            self._isLoading = isLoading
            self._loadError = loadError
        }

        func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
            guard let targetURL = navigationAction.request.url else {
                decisionHandler(.allow)
                return
            }
            let scheme = (targetURL.scheme ?? "").lowercased()
            let host = (targetURL.host ?? "").lowercased()

            // 拦截打开外部 App / 下载页 / 广告页，防止误触跳出雷达图
            if scheme != "http" && scheme != "https" && scheme != "about" {
                decisionHandler(.cancel)
                return
            }
            if host.contains("volctracer.com")
                || host.contains("apps.apple.com")
                || host.contains("itunes.apple.com")
                || host.contains("baidustatic.com")
                || host.contains("pos.baidu.com") {
                decisionHandler(.cancel)
                return
            }
            decisionHandler(.allow)
        }

        func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
            isLoading = true
            loadError = nil
        }

        func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
            isLoading = false
        }

        func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
            let nsErr = error as NSError
            if nsErr.code == NSURLErrorCancelled { return }
            isLoading = false
            loadError = "雷达图加载失败：\(error.localizedDescription)"
        }

        func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
            let nsErr = error as NSError
            if nsErr.code == NSURLErrorCancelled { return }
            isLoading = false
            loadError = "无法连接到彩云雷达：\(error.localizedDescription)"
        }
    }
}
