import Foundation
import SwiftUI
import UIKit
import WebKit

/// 包住一个 WKWebView 的浏览器对象：负责加载、前进后退、进度、错误与外部链接分流。
/// 整个 App 只有一个实例，切设置页再回来不会重新加载页面。
final class RadarBrowser: NSObject, ObservableObject {
    static let defaultServer = "https://radar.zichuanlan.top"

    let webView: WKWebView

    @Published private(set) var progress: Double = 0
    @Published private(set) var isLoading = false
    @Published private(set) var canGoBack = false
    @Published private(set) var canGoForward = false
    @Published private(set) var loadError: String?

    /// 当前站点主机名：判断“站内链接”和“外链”用
    private(set) var siteHost: String = ""

    private var observations: [NSKeyValueObservation] = []

    override init() {
        let config = WKWebViewConfiguration()
        config.allowsInlineMediaPlayback = true
        config.defaultWebpagePreferences.allowsContentJavaScript = true
        // 站点是 SPA：cookie / localStorage 要能落地，默认的 default() 就会持久化，这里显式写出来
        config.websiteDataStore = .default()

        webView = WKWebView(frame: .zero, configuration: config)
        super.init()

        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.allowsLinkPreview = true
        webView.isOpaque = false
        webView.backgroundColor = .white
        webView.scrollView.backgroundColor = .white
        webView.scrollView.keyboardDismissMode = .interactive
        webView.scrollView.contentInsetAdjustmentBehavior = .automatic

        // 下拉刷新：WKWebView 用的是自己的 scrollView，挂系统刷新控件即可
        let refresh = UIRefreshControl()
        refresh.tintColor = UIColor(red: 0.15, green: 0.39, blue: 0.92, alpha: 1)
        refresh.addTarget(self, action: #selector(pullToRefresh), for: .valueChanged)
        webView.scrollView.refreshControl = refresh

        observations = [
            webView.observe(\.estimatedProgress, options: [.new]) { [weak self] webView, _ in
                let value = webView.estimatedProgress
                DispatchQueue.main.async { self?.progress = value }
            },
            webView.observe(\.isLoading, options: [.new]) { [weak self] webView, _ in
                let loading = webView.isLoading
                DispatchQueue.main.async {
                    self?.isLoading = loading
                    if !loading { self?.webView.scrollView.refreshControl?.endRefreshing() }
                }
            },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] webView, _ in
                let value = webView.canGoBack
                DispatchQueue.main.async { self?.canGoBack = value }
            },
            webView.observe(\.canGoForward, options: [.new]) { [weak self] webView, _ in
                let value = webView.canGoForward
                DispatchQueue.main.async { self?.canGoForward = value }
            }
        ]
    }

    // MARK: - 加载

    /// 规范化用户输入的地址：补全协议、去掉首尾空白与多余斜杠
    static func normalizedURL(_ raw: String) -> URL? {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if !text.lowercased().hasPrefix("http://") && !text.lowercased().hasPrefix("https://") {
            text = "https://" + text
        }
        while text.hasSuffix("/") && text.count > 8 { text.removeLast() }
        guard let url = URL(string: text), let host = url.host, host.contains(".") || host == "localhost" else {
            return nil
        }
        return url
    }

    func load(_ raw: String) {
        guard let url = Self.normalizedURL(raw) else {
            loadError = "地址格式不对，示例：https://radar.zichuanlan.top 或 http://192.168.1.8:3000"
            return
        }
        siteHost = url.host ?? ""
        loadError = nil
        webView.load(URLRequest(url: url, cachePolicy: .useProtocolCachePolicy, timeoutInterval: 30))
    }

    func reload() {
        loadError = nil
        webView.reload()
    }

    func goBack() {
        guard webView.canGoBack else { return }
        webView.goBack()
    }

    func goForward() {
        guard webView.canGoForward else { return }
        webView.goForward()
    }

    @objc private func pullToRefresh() {
        loadError = nil
        webView.reload()
    }

    /// 清空 Cookie / 缓存 / localStorage：换了服务器或登录状态卡住时用
    func clearWebsiteData(completion: @escaping () -> Void) {
        let store = WKWebsiteDataStore.default()
        let types = WKWebsiteDataStore.allWebsiteDataTypes()
        store.removeData(ofTypes: types, modifiedSince: .distantPast) {
            URLCache.shared.removeAllCachedResponses()
            DispatchQueue.main.async(execute: completion)
        }
    }

    // MARK: - 外链分流

    /// 站外链接交给系统浏览器：App 只负责“自己的服务器”，不给别人当浏览器
    private func openExternally(_ url: URL) {
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
    }

    private func isInternal(_ url: URL) -> Bool {
        guard let host = url.host else { return true }
        if host == siteHost { return true }
        // 同域的 www 前缀也算站内
        return host == "www." + siteHost || siteHost == "www." + host
    }
}

// MARK: - 导航回调
extension RadarBrowser: WKNavigationDelegate {
    func webView(_ webView: WKWebView,
                 decidePolicyFor navigationAction: WKNavigationAction,
                 decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        guard let url = navigationAction.request.url else {
            decisionHandler(.allow)
            return
        }
        let scheme = url.scheme?.lowercased() ?? ""

        // tel: / mailto: 这类交给系统
        if scheme != "http" && scheme != "https" && scheme != "about" && scheme != "data" && scheme != "blob" {
            openExternally(url)
            decisionHandler(.cancel)
            return
        }

        // 只有“用户亲手点的链接”才做外链分流；服务器 302、OAuth 跳转这类重定向仍留在 App 内
        if navigationAction.navigationType == .linkActivated, !isInternal(url) {
            openExternally(url)
            decisionHandler(.cancel)
            return
        }

        decisionHandler(.allow)
    }

    func webView(_ webView: WKWebView, didStartProvisionalNavigation navigation: WKNavigation!) {
        loadError = nil
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        handle(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        handle(error)
    }

    private func handle(_ error: Error) {
        let nsError = error as NSError
        // 用户主动取消（点外链跳出）不算错误
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled { return }
        switch nsError.code {
        case NSURLErrorNotConnectedToInternet:
            loadError = "没有网络连接，连上 Wi-Fi 或流量后点重试"
        case NSURLErrorCannotFindHost, NSURLErrorDNSLookupFailed:
            loadError = "找不到这个服务器，检查地址是否写对、服务器是否已启动"
        case NSURLErrorTimedOut:
            loadError = "连接超时，服务器可能没启动或网络不通"
        case NSURLErrorCannotConnectToHost:
            loadError = "连不上服务器，确认端口和局域网地址是否正确"
        case NSURLErrorSecureConnectionFailed, NSURLErrorServerCertificateUntrusted:
            loadError = "证书不被信任，自建站点请用 http 或配置好证书"
        default:
            loadError = "页面加载失败：\(nsError.localizedDescription)"
        }
        webView.scrollView.refreshControl?.endRefreshing()
    }
}

// MARK: - 新窗口 / alert / 相机等
extension RadarBrowser: WKUIDelegate {
    /// target="_blank"：站内链接在当前页打开，站外直接跳系统浏览器
    func webView(_ webView: WKWebView,
                 createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction,
                 windowFeatures: WKWindowFeatures) -> WKWebView? {
        guard let url = navigationAction.request.url else { return nil }
        if isInternal(url) {
            webView.load(navigationAction.request)
        } else {
            openExternally(url)
        }
        return nil
    }
}