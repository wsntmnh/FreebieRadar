import SwiftUI
import WebKit

struct RadarRootView: View {
    @StateObject private var browser = RadarBrowser()
    @AppStorage("server_url") private var savedServer = RadarBrowser.defaultServer

    @State private var showSettings = false
    @State private var booted = false

    private var displayHost: String {
        URL(string: savedServer)?.host ?? savedServer
    }

    var body: some View {
        WebViewHost(browser: browser)
            .ignoresSafeArea(.container, edges: .bottom)
            .safeAreaInset(edge: .bottom, spacing: 0) { bottomBar }
            .overlay(alignment: .top) { progressBar }
            .overlay { if let message = browser.loadError { errorOverlay(message) } }
            .background(Color.white)
            .sheet(isPresented: $showSettings) {
                RadarSettingsView(
                    server: $savedServer,
                    currentHost: displayHost,
                    onApply: { value in
                        savedServer = value
                        browser.load(value)
                    },
                    onClearData: { browser.clearWebsiteData { browser.reload() } }
                )
            }
            .onAppear {
                guard !booted else { return }
                booted = true
                browser.load(savedServer)
            }
    }

    // MARK: - 顶部进度条
    @ViewBuilder
    private var progressBar: some View {
        if browser.isLoading && browser.progress < 1 {
            GeometryReader { geo in
                Rectangle()
                    .fill(Color(red: 0.15, green: 0.39, blue: 0.92))
                    .frame(width: max(2, geo.size.width * browser.progress), height: 2.5)
                    .animation(.easeOut(duration: 0.25), value: browser.progress)
            }
            .frame(height: 2.5)
            .transition(.opacity)
        }
    }

    // MARK: - 底部工具条
    private var bottomBar: some View {
        HStack(spacing: 0) {
            barButton("chevron.left", enabled: browser.canGoBack) { browser.goBack() }
            barButton("chevron.right", enabled: browser.canGoForward) { browser.goForward() }
            barButton("arrow.clockwise", enabled: true) { browser.reload() }
            barButton("house", enabled: true) {
                showSettings = false
                browser.load(savedServer)
            }
            barButton("gearshape", enabled: true) { showSettings = true }
        }
        .padding(.top, 6)
        .padding(.bottom, 2)
        .background(.regularMaterial)
        .overlay(alignment: .top) {
            Rectangle().fill(Color.black.opacity(0.08)).frame(height: 0.5)
        }
    }

    private func barButton(_ icon: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            action()
        }) {
            Image(systemName: icon)
                .font(.system(size: 19, weight: .medium))
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundColor(enabled ? Color(white: 0.15) : Color(white: 0.78))
        .disabled(!enabled)
    }

    // MARK: - 加载失败
    private func errorOverlay(_ message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "wifi.exclamationmark")
                .font(.system(size: 40, weight: .light))
                .foregroundColor(Color(white: 0.55))
            Text("打开失败")
                .font(.headline)
            Text(message)
                .font(.subheadline)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
            HStack(spacing: 12) {
                Button("重试") { browser.reload() }
                    .buttonStyle(.borderedProminent)
                    .tint(Color(red: 0.15, green: 0.39, blue: 0.92))
                Button("改地址") { showSettings = true }
                    .buttonStyle(.bordered)
            }
            .padding(.top, 4)
            Text("当前：\(savedServer)")
                .font(.caption)
                .foregroundColor(Color(white: 0.6))
                .padding(.top, 6)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.white)
    }
}

/// WKWebView 的 SwiftUI 宿主：只做装配，不重建 webView
private struct WebViewHost: UIViewRepresentable {
    let browser: RadarBrowser

    func makeUIView(context: Context) -> WKWebView {
        browser.webView
    }

    func updateUIView(_ uiView: WKWebView, context: Context) {}
}

// MARK: - 设置
struct RadarSettingsView: View {
    @Binding var server: String
    let currentHost: String
    let onApply: (String) -> Void
    let onClearData: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var draft: String = ""
    @State private var showClearConfirm = false
    @State private var tip: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("https://radar.zichuanlan.top", text: $draft)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                        .submitLabel(.go)
                        .onSubmit { apply() }
                } header: {
                    Text("服务器地址")
                } footer: {
                    if let tip = tip {
                        Text(tip).foregroundColor(.red)
                    } else {
                        Text("资源雷达是自托管服务，App 只是它的客户端。用官方演示站就保持默认；自己部署的填你的地址，局域网形如 http://192.168.1.8:3000。")
                    }
                }

                Section("快捷填入") {
                    row(title: "官方演示站", value: "https://radar.zichuanlan.top")
                    row(title: "本机 Docker（同一 Wi-Fi）", value: "http://localhost:3000")
                }

                Section {
                    Button("保存并加载") { apply() }
                    Button("清除网站数据", role: .destructive) { showClearConfirm = true }
                } footer: {
                    Text("清除会退出登录状态并删掉本地缓存，页面需要重新加载。")
                }

                Section {
                    LabeledContent("当前主机", value: currentHost)
                    LabeledContent("客户端版本", value: Bundle.main.appVersionText)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear { draft = server }
            .confirmationDialog("清除所有网站数据？", isPresented: $showClearConfirm, titleVisibility: .visible) {
                Button("清除", role: .destructive) {
                    onClearData()
                    dismiss()
                }
            }
        }
    }

    private func row(title: String, value: String) -> some View {
        Button {
            draft = value
            tip = nil
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).foregroundColor(.primary)
                    Text(value).font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                if draft == value {
                    Image(systemName: "checkmark").foregroundColor(.blue)
                }
            }
        }
    }

    private func apply() {
        guard RadarBrowser.normalizedURL(draft) != nil else {
            tip = "地址不对，需要 http(s):// 开头并且带域名或 IP，例如 http://192.168.1.8:3000"
            return
        }
        tip = nil
        let value = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        server = value
        onApply(value)
        dismiss()
    }
}

extension Bundle {
    var appVersionText: String {
        let short = infoDictionary?["CFBundleShortVersionString"] as? String ?? "—"
        let build = infoDictionary?["CFBundleVersion"] as? String ?? "—"
        return "\(short) (\(build))"
    }
}