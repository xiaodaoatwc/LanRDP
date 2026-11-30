import AppKit
import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var store: Store

    @State private var versionText: String?
    @State private var isChecking = false

    private var resolvedPath: String {
        store.resolvedBinaryPath ?? L10n.t("未找到")
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("设置")
                        .font(.system(size: 28, weight: .bold, design: .rounded))
                    Text("FreeRDP、证书和配置文件")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)

            Divider()

            Form {
                Section(L10n.t("语言")) {
                    Picker(L10n.t("语言"), selection: $store.settings.language) {
                        ForEach(AppLanguage.allCases) { language in
                            Text(language.title).tag(language)
                        }
                    }
                }

                Section("FreeRDP") {
                    TextField("sdl-freerdp 路径", text: $store.settings.binaryPath, prompt: Text("留空则自动检测"))

                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(L10n.f("当前使用：%@", resolvedPath))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .textSelection(.enabled)
                        Spacer()
                        Button("选择…") { chooseBinary() }
                        Button("自动检测") { store.settings.binaryPath = "" }
                    }

                    HStack(spacing: 12) {
                        Button("检查版本") { checkVersion() }
                            .disabled(isChecking)
                        if isChecking {
                            ProgressView()
                                .controlSize(.small)
                        }
                        if let versionText {
                            Text(versionText)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }

                    Text("App 内已打包一份 sdl-freerdp。也可以指定 Homebrew 安装的版本（/opt/homebrew/bin/sdl-freerdp）。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("默认设置") {
                    Picker("新电脑的证书策略", selection: $store.settings.defaultCertificatePolicy) {
                        ForEach(CertificatePolicy.allCases) { policy in
                            Text(policy.title).tag(policy)
                        }
                    }
                    Text(store.settings.defaultCertificatePolicy.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)

                    Toggle("显示最常访问", isOn: $store.settings.showMostVisited)
                    Text("在左侧“电脑”下显示按访问频率排序的入口。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("网络") {
                    Picker("UDP 传输（实验）", selection: udpModeBinding) {
                        ForEach(UDPMode.allCases) { mode in
                            Text(mode.title).tag(mode)
                        }
                    }
                    Text(udpModeBinding.wrappedValue.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("需要 Windows 放行 UDP 3389，且网络（含 VPN）允许 UDP；不可用时自动回退 TCP。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("维护") {
                    HStack {
                        Button("打开钥匙串访问") { openKeychainAccess() }
                        Button("打开配置文件夹") { store.openConfigFolder() }
                        Button("打开日志文件夹") { store.openLogsFolder() }
                    }
                    Text("钥匙串条目搜索 LanRDP 或 com.lanrdp.credentials；配置和日志位于 ~/Library/Application Support/LanRDP。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("开源许可") {
                    HStack {
                        Button("查看第三方许可") { openNotices() }
                        Button("打开许可证文件夹") { openLicensesFolder() }
                    }
                    Text("FreeRDP 3.33.0（Apache-2.0，已修改）、SDL3/SDL3_ttf（zlib）、FreeType（FTL）、OpenSSL（Apache-2.0）。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("更新") {
                    HStack(spacing: 12) {
                        Button {
                            openReleasesPage()
                        } label: {
                            Label("查找新版本", systemImage: "arrow.down.circle")
                        }
                        Text("在浏览器中打开 GitHub 发布页，下载最新的安装包。")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let releasesURL = URL(string: "https://github.com/xiaodaoatwc/LanRDP/releases/latest") {
                        Link("https://github.com/xiaodaoatwc/LanRDP/releases/latest",
                             destination: releasesURL)
                            .font(.caption)
                    }
                    Text("下载资产 LanRDP-x.y.z-universal.dmg。若 macOS 提示“无法验证开发者”，请在 Finder 中右键该 App 选择“打开”。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }

                Section("关于") {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "desktopcomputer")
                            .font(.system(size: 28))
                            .foregroundStyle(Color.accentColor)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("LanRDP \(appVersionText)")
                                .font(.headline)
                                .textSelection(.enabled)
                            Text("一个 RDP 的 macOS 小工具，可用于局域网或广域网。使用 FreeRDP 连接，不依赖 Microsoft 账号，也没有联网检查。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("LanRDP 原始代码：MIT License，Copyright (c) 2026 xiaodaoatwc。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Text("凭据保存在 macOS 钥匙串，并有 0600 本地 fallback；密码通过 askpass 助手传入，不出现在进程参数里。")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .formStyle(.grouped)
        }
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private var appVersionText: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let short = info["CFBundleShortVersionString"] as? String ?? "?"
        let build = info["CFBundleVersion"] as? String ?? "?"
        return "\(short) (build \(build))"
    }

    private func openKeychainAccess() {
        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Keychain Access.app"))
    }

    private func openReleasesPage() {
        guard let url = URL(string: "https://github.com/xiaodaoatwc/LanRDP/releases/latest") else {
            return
        }
        if !NSWorkspace.shared.open(url) {
            store.lastError = AppAlert(
                title: L10n.t("无法打开浏览器"),
                message: L10n.t("请手动访问 https://github.com/xiaodaoatwc/LanRDP/releases/latest")
            )
        }
    }

    private var udpModeBinding: Binding<UDPMode> {
        Binding(
            get: {
                if let mode = store.settings.udpMode {
                    return mode
                }
                return (store.settings.preferUDP == true) ? .preferred : .off
            },
            set: { store.settings.udpMode = $0 }
        )
    }

    private func openNotices() {
        if let url = Bundle.main.url(forResource: "THIRD_PARTY_NOTICES", withExtension: "md") {
            NSWorkspace.shared.open(url)
        }
    }

    private func openLicensesFolder() {
        if let url = Bundle.main.url(forResource: "Licenses", withExtension: nil) {
            NSWorkspace.shared.open(url)
        }
    }

    private func chooseBinary() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "选择"
        if panel.runModal() == .OK, let url = panel.url {
            store.settings.binaryPath = url.path
            versionText = nil
        }
    }

    private func checkVersion() {
        guard let binary = store.resolvedBinaryPath else {
            versionText = L10n.t("未找到 sdl-freerdp")
            return
        }
        isChecking = true
        versionText = nil
        Task {
            let version = await RDPLauncher.version(of: binary)
            await MainActor.run {
                versionText = version ?? L10n.t("无法获取版本")
                isChecking = false
            }
        }
    }
}
