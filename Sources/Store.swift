import AppKit
import Combine
import Foundation

@MainActor
final class Store: ObservableObject {
    @Published var pcs: [PC] = [] { didSet { scheduleSave() } }
    @Published var groups: [PCGroup] = [] { didSet { scheduleSave() } }
    @Published var credentials: [Credential] = [] { didSet { scheduleSave() } }
    @Published var settings: AppSettings = AppSettings() {
        didSet {
            L10n.language = settings.language
            scheduleSave()
        }
    }

    @Published var activeSessionIDs: Set<UUID> = []
    @Published var probingPCIDs: Set<UUID> = []
    @Published var lastError: AppAlert?
    @Published var pendingPassword: PasswordPrompt?
    @Published var certPrompt: CertPrompt?

    struct CertPrompt: Identifiable {
        let id = UUID()
        let pcID: UUID
        let pcName: String
        let host: String
        let port: Int
        let subject: String
        let issuer: String
        let fingerprint: String
        let changed: Bool
        let oldSubject: String
        let oldIssuer: String
        let oldFingerprint: String
    }

    private let configDirectory: URL
    private let logsDirectory: URL
    private let configURL: URL
    private var isLoading = true
    private var saveWorkItem: DispatchWorkItem?
    private var processes: [UUID: Process] = [:]
    private var logHandles: [UUID: FileHandle] = [:]
    private var logURLs: [UUID: URL] = [:]
    private var monitors: [UUID: Timer] = [:]
    private var failureHandled: Set<UUID> = []
    private var ignoredExitIDs: Set<UUID> = []
    private var askpassArtifacts: [UUID: AskpassArtifacts] = [:]
    private var launchCredentials: [UUID: (username: String, domain: String, password: String, quality: QualityPreset)] = [:]
    private var clipboardBridges: [UUID: ClipboardBridge] = [:]
    private var fileProviderBridge: FileProviderBridge?
    private var passwordCache: [UUID: String] = [:]
    private lazy var passwordVault = PasswordVault(
        url: configDirectory.appendingPathComponent("passwords-fallback.json")
    )

    private struct AskpassArtifacts {
        let directory: URL
        let script: URL
    }

    var configDirectoryURL: URL { configDirectory }
    var logsDirectoryURL: URL { logsDirectory }

    var ungroupedPCs: [PC] {
        pcs.filter { $0.groupID == nil }
    }

    var mostVisitedPCs: [PC] {
        let visited = pcs.filter { $0.visitCountValue > 0 || $0.lastConnected != nil }
        let sorted = visited.sorted { lhs, rhs in
            if lhs.visitCountValue != rhs.visitCountValue {
                return lhs.visitCountValue > rhs.visitCountValue
            }
            let leftDate = lhs.lastConnected ?? .distantPast
            let rightDate = rhs.lastConnected ?? .distantPast
            if leftDate != rightDate {
                return leftDate > rightDate
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
        return Array(sorted.prefix(6))
    }

    init(baseDirectory: URL? = nil) {
        let fileManager = FileManager.default
        let appSupport = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let base = baseDirectory ?? appSupport
        configDirectory = base.appendingPathComponent("LanRDP", isDirectory: true)
        logsDirectory = configDirectory.appendingPathComponent("Logs", isDirectory: true)
        configURL = configDirectory.appendingPathComponent("config.json")
        try? fileManager.createDirectory(at: configDirectory, withIntermediateDirectories: true)
        try? fileManager.createDirectory(at: logsDirectory, withIntermediateDirectories: true)
        load()
        L10n.language = settings.language
        migrateKeychainLabels()
        let fp = FileProviderBridge()
        fileProviderBridge = fp
        fp.start()
    }

    private func migrateKeychainLabels() {
        let defaultsKey = "LanRDPKeychainLabelsMigratedV1"
        guard !UserDefaults.standard.bool(forKey: defaultsKey) else { return }

        for credential in credentials {
            Keychain.setLabel(
                "LanRDP: \(credential.name)",
                description: "LanRDP shared credential",
                for: credential.id,
                service: Keychain.credentialService
            )
        }
        for pc in pcs {
            let name = pc.name.isEmpty ? pc.host : pc.name
            Keychain.setLabel(
                "LanRDP: \(name)",
                description: "LanRDP PC password",
                for: pc.id,
                service: Keychain.pcService
            )
        }
        UserDefaults.standard.set(true, forKey: defaultsKey)
    }

    // MARK: - Persistence

    private func load() {
        defer { isLoading = false }
        guard let data = try? Data(contentsOf: configURL),
              let config = try? JSONDecoder().decode(AppConfig.self, from: data) else {
            return
        }
        pcs = config.pcs
        groups = config.groups
        credentials = config.credentials
        settings = config.settings
    }

    private func scheduleSave() {
        guard !isLoading else { return }
        saveWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.save()
        }
        saveWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: item)
    }

    private func save() {
        let config = AppConfig(pcs: pcs, groups: groups, credentials: credentials, settings: settings)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode(config) else { return }
        try? data.write(to: configURL, options: .atomic)
    }

    // MARK: - Lookups

    func group(for id: UUID?) -> PCGroup? {
        guard let id else { return nil }
        return groups.first { $0.id == id }
    }

    func groupName(for id: UUID?) -> String? {
        group(for: id)?.name
    }

    func credential(for pc: PC) -> Credential? {
        guard let id = pc.credentialID else { return nil }
        return credentials.first { $0.id == id }
    }

    func credentialName(for pc: PC) -> String? {
        credential(for: pc)?.name
    }

    func password(for credential: Credential) -> String? {
        if let cached = passwordCache[credential.id] {
            return cached
        }
        if let fallback = passwordVault.password(for: credential.id), !fallback.isEmpty {
            passwordCache[credential.id] = fallback
            return fallback
        }
        // Deliberately no keychain read here: after a rebuild the ad-hoc
        // signature no longer matches the saved item and macOS would pop its
        // "LanRDP wants to access …" panel in the middle of connecting. The
        // connect flow asks for the remote password instead (the prompt can
        // read the keychain explicitly if the user wants to).
        return nil
    }

    func password(for pc: PC) -> String? {
        if let cached = passwordCache[pc.id] {
            return cached
        }
        if let fallback = passwordVault.password(for: pc.id), !fallback.isEmpty {
            passwordCache[pc.id] = fallback
            return fallback
        }
        return nil
    }

    /// True when the keychain holds an entry for this PC that was not read
    /// automatically. The connect prompt then offers an explicit
    /// "read from keychain" action, which is the only path allowed to show the
    /// macOS keychain authorization panel.
    func hasKeychainPassword(for pc: PC) -> Bool {
        if passwordCache[pc.id] != nil { return false }
        if let fallback = passwordVault.password(for: pc.id), !fallback.isEmpty { return false }
        return Keychain.hasItem(for: pc.id, service: Keychain.pcService)
    }

    func hasKeychainPassword(for credential: Credential) -> Bool {
        if passwordCache[credential.id] != nil { return false }
        if let fallback = passwordVault.password(for: credential.id), !fallback.isEmpty { return false }
        return Keychain.hasItem(for: credential.id)
    }

    func hasKeychainPassword(for prompt: PasswordPrompt) -> Bool {
        if let credential = prompt.credential {
            return hasKeychainPassword(for: credential)
        }
        return hasKeychainPassword(for: prompt.pc)
    }

    /// Explicit, user initiated read: macOS may ask for the keychain password here.
    func readKeychainPassword(for prompt: PasswordPrompt) -> String? {
        let password: String?
        let id: UUID
        if let credential = prompt.credential {
            id = credential.id
            password = Keychain.password(for: credential.id)
        } else {
            id = prompt.pc.id
            password = Keychain.password(for: prompt.pc.id, service: Keychain.pcService)
        }
        guard let password, !password.isEmpty else { return nil }
        passwordVault.setPassword(password, for: id)
        passwordCache[id] = password
        return password
    }

    func hasPassword(for credential: Credential) -> Bool {
        if passwordCache[credential.id] != nil { return true }
        if let fallback = passwordVault.password(for: credential.id), !fallback.isEmpty { return true }
        return Keychain.hasItem(for: credential.id)
    }

    func hasPassword(for pc: PC) -> Bool {
        if passwordCache[pc.id] != nil { return true }
        if let fallback = passwordVault.password(for: pc.id), !fallback.isEmpty { return true }
        return Keychain.hasItem(for: pc.id, service: Keychain.pcService)
    }

    func usedCount(for credential: Credential) -> Int {
        pcs.filter { $0.credentialID == credential.id }.count
    }

    var resolvedBinaryPath: String? {
        RDPLauncher.resolveBinary(customPath: settings.binaryPath)
    }

    // MARK: - PCs

    func addPC(_ pc: PC) {
        pcs.append(pc)
    }

    func updatePC(_ pc: PC) {
        guard let index = pcs.firstIndex(where: { $0.id == pc.id }) else { return }
        pcs[index] = pc
    }

    func deletePC(_ pc: PC) {
        monitors[pc.id]?.invalidate()
        monitors[pc.id] = nil
        if let process = processes[pc.id], process.isRunning {
            ignoredExitIDs.insert(pc.id)
            process.terminate()
        }
        processes[pc.id] = nil
        activeSessionIDs.remove(pc.id)
        passwordVault.deletePassword(for: pc.id)
        Keychain.deletePassword(for: pc.id, service: Keychain.pcService)
        // Forget the accepted certificate as well, like removing a connection in
        // Microsoft Remote Desktop.
        try? FileManager.default.removeItem(at: RDPLauncher.savedCertificateURL(for: pc))
        pcs.removeAll { $0.id == pc.id }
    }

    func movePC(_ pc: PC, to groupID: UUID?) {
        movePC(id: pc.id, to: groupID)
    }

    func movePC(id: UUID, to groupID: UUID?) {
        guard let index = pcs.firstIndex(where: { $0.id == id }) else { return }
        guard pcs[index].groupID != groupID else { return }
        pcs[index].groupID = groupID
    }

    func clearCertificate(for pc: PC) {
        // Also forget the fingerprint the app remembered for the "ask" policy.
        if let index = pcs.firstIndex(where: { $0.id == pc.id }),
           pcs[index].acceptedFingerprint != nil
        {
            pcs[index].acceptedFingerprint = nil
        }
        let url = RDPLauncher.savedCertificateURL(for: pc)
        do {
            try FileManager.default.removeItem(at: url)
            lastError = AppAlert(
                title: L10n.t("证书缓存已清除"),
                message: L10n.f("下次连接 %@:%ld 时会重新接受/校验证书。", pc.host, pc.port)
            )
        } catch let error as CocoaError where error.code == .fileNoSuchFile {
            lastError = AppAlert(
                title: L10n.t("没有证书缓存"),
                message: L10n.f("没有找到 %@，可以直接重新连接。", url.lastPathComponent)
            )
        } catch {
            lastError = AppAlert(title: L10n.t("清除证书失败"), message: error.localizedDescription)
        }
    }

    // MARK: - Groups

    @discardableResult
    func addGroup(named name: String) -> PCGroup? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let group = PCGroup(name: trimmed)
        groups.append(group)
        return group
    }

    func renameGroup(_ group: PCGroup, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let index = groups.firstIndex(where: { $0.id == group.id }) else { return }
        groups[index].name = trimmed
    }

    func deleteGroup(_ group: PCGroup) {
        for index in pcs.indices where pcs[index].groupID == group.id {
            pcs[index].groupID = nil
        }
        groups.removeAll { $0.id == group.id }
    }

    // MARK: - Credentials

    func addCredential(_ credential: Credential, password: String) {
        credentials.append(credential)
        guard !password.isEmpty else { return }
        setPassword(password, for: credential)
    }

    func updateCredential(_ credential: Credential, newPassword: String?) {
        guard let index = credentials.firstIndex(where: { $0.id == credential.id }) else { return }
        credentials[index] = credential
        guard let newPassword, !newPassword.isEmpty else { return }
        setPassword(newPassword, for: credential)
    }

    func deleteCredential(_ credential: Credential) {
        for index in pcs.indices where pcs[index].credentialID == credential.id {
            pcs[index].credentialID = nil
        }
        credentials.removeAll { $0.id == credential.id }
        passwordVault.deletePassword(for: credential.id)
        Keychain.deletePassword(for: credential.id)
    }

    func setPassword(_ password: String, for credential: Credential) {
        passwordCache[credential.id] = password
        passwordVault.setPassword(password, for: credential.id)
        do {
            try Keychain.setPassword(
                password,
                for: credential.id,
                label: "LanRDP: \(credential.name)",
                description: "LanRDP shared credential"
            )
        } catch {
            // The 0600 fallback is still available; don't block the user.
            NSLog("LanRDP keychain write failed: %@", error.localizedDescription)
        }
    }

    func setPassword(_ password: String, for pc: PC) {
        passwordCache[pc.id] = password
        passwordVault.setPassword(password, for: pc.id)
        let name = pc.name.isEmpty ? pc.host : pc.name
        do {
            try Keychain.setPassword(
                password,
                for: pc.id,
                service: Keychain.pcService,
                label: "LanRDP: \(name)",
                description: "LanRDP PC password"
            )
        } catch {
            NSLog("LanRDP keychain write failed: %@", error.localizedDescription)
        }
    }

    func clearPassword(for pc: PC) {
        passwordCache.removeValue(forKey: pc.id)
        passwordVault.deletePassword(for: pc.id)
        Keychain.deletePassword(for: pc.id, service: Keychain.pcService)
    }

    private var effectiveUDPMode: UDPMode {
        if let mode = settings.udpMode {
            return mode
        }
        return (settings.preferUDP == true) ? .preferred : .off
    }

    // MARK: - Certificate prompt

    private func readCertPrompt(pcID: UUID, displayName: String) -> CertPrompt? {
        let file = logsDirectory.appendingPathComponent("\(pcID.uuidString).cert")
        guard let text = try? String(contentsOf: file, encoding: .utf8) else { return nil }
        try? FileManager.default.removeItem(at: file)

        var values: [String: String] = [:]
        for line in text.split(separator: "\n") {
            guard let idx = line.firstIndex(of: "=") else { continue }
            values[String(line[..<idx])] = String(line[line.index(after: idx)...])
        }
        let port = Int(values["port"] ?? "") ?? 3389
        let host = values["host"] ?? ""
        let name = displayName.isEmpty ? host : displayName
        return CertPrompt(
            pcID: pcID,
            pcName: name,
            host: host,
            port: port,
            subject: values["subject"] ?? "",
            issuer: values["issuer"] ?? "",
            fingerprint: values["fingerprint"] ?? "",
            changed: (values["type"] ?? "") == "changed",
            oldSubject: values["old_subject"] ?? "",
            oldIssuer: values["old_issuer"] ?? "",
            oldFingerprint: values["old_fingerprint"] ?? ""
        )
    }

    private func showCertAlert(_ prompt: CertPrompt) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = prompt.changed
            ? L10n.t("远程计算机的证书已更改")
            : L10n.t("无法验证远程计算机的证书")
        alert.informativeText = certificateMessage(prompt)
        alert.addButton(withTitle: L10n.t("接受并连接"))
        alert.addButton(withTitle: L10n.t("取消"))
        NSApp.activate(ignoringOtherApps: true)
        if let window = NSApp.windows.first {
            window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
            window.makeKeyAndOrderFront(nil)
        }
        let response = alert.runModal()
        if response == .alertFirstButtonReturn {
            acceptCertPrompt()
        } else {
            declineCertPrompt()
        }
    }

    private func certificateMessage(_ prompt: CertPrompt) -> String {
        var lines: [String] = []
        lines.append(L10n.f("%@（%@:%ld）", prompt.pcName, prompt.host, prompt.port))
        lines.append("")
        lines.append(L10n.t("主题：") + prompt.subject)
        lines.append(L10n.t("颁发者：") + prompt.issuer)
        if !prompt.fingerprint.isEmpty {
            lines.append(L10n.t("指纹：") + prompt.fingerprint)
        }
        if prompt.changed {
            lines.append("")
            lines.append(L10n.t("之前的证书："))
            if !prompt.oldSubject.isEmpty {
                lines.append(L10n.t("主题：") + prompt.oldSubject)
            }
            if !prompt.oldFingerprint.isEmpty {
                lines.append(L10n.t("指纹：") + prompt.oldFingerprint)
            }
            lines.append("")
            lines.append(L10n.t("证书与上次连接时不一致，可能被篡改。请确认这是预期的改动。"))
        } else {
            lines.append("")
            lines.append(L10n.t("无法验证该证书（可能是自签名证书）。只有在信任这台计算机时才应继续。"))
        }
        return lines.joined(separator: "\n")
    }

    func acceptCertPrompt() {
        guard let prompt = certPrompt else { return }
        certPrompt = nil
        guard var pc = pcs.first(where: { $0.id == prompt.pcID }) else { return }
        pc.acceptedFingerprint = prompt.fingerprint
        updatePC(pc)
        if let creds = launchCredentials[prompt.pcID] {
            launch(
                pc: pc,
                username: creds.username,
                domain: creds.domain,
                password: creds.password,
                quality: creds.quality
            )
        }
    }

    func declineCertPrompt() {
        guard let prompt = certPrompt else { return }
        certPrompt = nil
        let file = logsDirectory.appendingPathComponent("\(prompt.pcID.uuidString).cert")
        try? FileManager.default.removeItem(at: file)
    }

    // MARK: - Connecting

    func connect(_ pc: PC) {
        if let credential = credential(for: pc) {
            if let password = password(for: credential), !password.isEmpty {
                beginLaunch(pc: pc, username: credential.username, domain: credential.domain, password: password)
            } else {
                pendingPassword = PasswordPrompt(
                    pc: pc,
                    credential: credential,
                    username: credential.username,
                    domain: credential.domain
                )
            }
            return
        }

        let username = (pc.username ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let domain = (pc.domain ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if let password = password(for: pc), !password.isEmpty {
            beginLaunch(pc: pc, username: username, domain: domain, password: password)
        } else {
            pendingPassword = PasswordPrompt(
                pc: pc,
                credential: nil,
                username: username,
                domain: domain
            )
        }
    }

    func connect(
        pc: PC,
        credential: Credential?,
        username: String,
        domain: String,
        password: String,
        savePassword: Bool
    ) {
        var updated = pc
        updated.username = username
        updated.domain = domain
        updatePC(updated)

        // Only remember the password when the user asked for it. Otherwise the
        // next connect must ask again (the cache used to keep it for the whole
        // app run even with the box unchecked).
        if savePassword {
            if let credential {
                setPassword(password, for: credential)
            } else {
                setPassword(password, for: updated)
            }
        }
        beginLaunch(pc: updated, username: username, domain: domain, password: password)
    }

    private func beginLaunch(pc: PC, username: String, domain: String, password: String) {
        guard !probingPCIDs.contains(pc.id) else { return }

        let preset = pc.qualityPreset
        if preset != .auto {
            launch(pc: pc, username: username, domain: domain, password: password, quality: preset)
            return
        }

        probingPCIDs.insert(pc.id)
        Task { [weak self] in
            guard let self else { return }
            let resolution = await NetworkProbe.resolve(
                host: pc.host,
                port: UInt16(clamping: pc.port)
            )
            self.probingPCIDs.remove(pc.id)
            NSLog("LanRDP auto quality: %@", resolution.summary)
            self.launch(
                pc: pc,
                username: username,
                domain: domain,
                password: password,
                quality: resolution.preset
            )
        }
    }

    func launch(
        pc: PC,
        username: String,
        domain: String,
        password: String,
        quality: QualityPreset = .balanced
    ) {
        guard let binary = resolvedBinaryPath else {
            lastError = AppAlert(
                title: L10n.t("找不到 sdl-freerdp"),
                message: L10n.t("请确认 FreeRDP 已安装（brew install freerdp），或在“设置”中指定 sdl-freerdp 的路径。")
            )
            return
        }

        if let existing = processes[pc.id], existing.isRunning {
            ignoredExitIDs.insert(pc.id)
            existing.terminate()
        }
        cleanupAskpass(for: pc.id)

        let logURL = logsDirectory.appendingPathComponent("\(pc.id.uuidString).log")
        FileManager.default.createFile(atPath: logURL.path, contents: nil)
        guard let logHandle = try? FileHandle(forWritingTo: logURL) else {
            lastError = AppAlert(title: L10n.t("无法创建日志"), message: logURL.path)
            return
        }

        let process = Process()
        process.executableURL = URL(fileURLWithPath: binary)
        process.arguments = RDPLauncher.buildArguments(
            pc: pc,
            username: username,
            domain: domain,
            quality: quality,
            udpMode: effectiveUDPMode
        )
        process.currentDirectoryURL = logsDirectory
        process.standardOutput = FileHandle.nullDevice
        process.standardError = logHandle

        // FreeRDP can ask for the password more than once (NLA and logon).
        // /from-stdin only covers the first prompt, so also provide an
        // askpass helper that returns the same password every time.
        var environment = ProcessInfo.processInfo.environment
        switch settings.language {
        case .chinese:
            environment["LANRDP_LANG"] = "zh"
        case .english:
            environment["LANRDP_LANG"] = "en"
        case .system:
            let preferred = Locale.preferredLanguages.first?.lowercased() ?? "en"
            environment["LANRDP_LANG"] = preferred.hasPrefix("zh") ? "zh" : "en"
        }
        if pc.displayMode == .fixedSize && !pc.multiMonitor {
            // Keep the session at the configured resolution while the window stays
            // resizable; the client scales the image into the window.
            environment["LANRDP_SCALE_TO_WINDOW"] = "1"
            environment["LANRDP_FIXED_SIZE"] =
                "\(max(pc.width, 640))x\(max(pc.height, 480))"
        }
        environment["LANRDP_FILTER"] = (pc.renderFilter ?? .linear) == .nearest ? "nearest" : "linear"
        if pc.hiDPI == true {
            // Ask the client to report the logical monitor size (window pixels
            // divided by the display scale, which the client reads from SDL).
            environment["LANRDP_LOGICAL_MONITOR"] = "1"
            if pc.displayMode == .fullScreen {
                // The client derives the logical fullscreen size from the monitor
                // pixels and the display scale; no extra hint needed.
            } else if !pc.multiMonitor {
                // Start the session at the logical size but keep the window at the
                // configured point size, so the first frame already matches HiDPI
                // (no high-resolution flash before the layout switch).
                environment["LANRDP_WINDOW_SIZE"] =
                    "\(max(pc.width, 640))x\(max(pc.height, 480))"
            }
        }
        let certFile = logsDirectory.appendingPathComponent("\(pc.id.uuidString).cert")
        try? FileManager.default.removeItem(at: certFile)
        if pc.certificatePolicy == .ask {
            // The client writes the certificate details here instead of showing an
            // SDL dialog; the app presents a native alert and reconnects on accept.
            environment["LANRDP_CERT_FILE"] = certFile.path
        }
        launchCredentials[pc.id] = (username, domain, password, quality)
        if let askpass = makeAskpass(pcID: pc.id, password: password) {
            environment["FREERDP_ASKPASS"] = askpass.script.path
            askpassArtifacts[pc.id] = askpass
        }
        if let bridge = ClipboardBridge(id: pc.id) {
            bridge.onFiles = { [weak self] items in
                self?.fileProviderBridge?.publish(items: items, from: bridge)
            }
            bridge.start()
            clipboardBridges[pc.id] = bridge
            environment["LANRDP_CLIPBOARD_SOCKET"] = bridge.path
            if let mirror = self.fileProviderBridge?.mirrorCurrentURL {
                // Other LanRDP windows read the current offer's file tree through
                // this stable, fully-enumerable mirror instead of the dataless
                // File Provider placeholders.
                environment["LANRDP_CLIPBOARD_MIRROR"] = mirror.path
            }
        }
        process.environment = environment

        let inputPipe = Pipe()
        process.standardInput = inputPipe

        let pcID = pc.id
        let displayName = pc.name.isEmpty ? pc.host : pc.name
        let launchedAt = Date()
        process.terminationHandler = { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.monitors[pcID]?.invalidate()
                self.monitors[pcID] = nil
                self.activeSessionIDs.remove(pcID)
                self.processes[pcID] = nil
                try? self.logHandles[pcID]?.close()
                self.logHandles[pcID] = nil
                self.cleanupAskpass(for: pcID)
                if let bridge = self.clipboardBridges[pcID] {
                    self.fileProviderBridge?.unregister(bridge)
                    bridge.stop()
                }
                self.clipboardBridges[pcID] = nil

                if let prompt = self.readCertPrompt(pcID: pcID, displayName: displayName) {
                    NSLog("LanRDP cert prompt: %@ %@", prompt.pcName, prompt.fingerprint)
                    self.failureHandled.insert(pcID)
                    self.certPrompt = prompt
                    self.showCertAlert(prompt)
                } else if !self.failureHandled.contains(pcID) && !self.ignoredExitIDs.contains(pcID) {
                    let tail = self.logTail(at: logURL)
                    let ranLongEnoughToBeARealSession = Date().timeIntervalSince(launchedAt) > 10
                    let certificateFailure = !ranLongEnoughToBeARealSession
                        && tail.lowercased().contains("host key verification failed")
                    if self.looksLikeFailure(tail) || certificateFailure {
                        self.lastError = self.failureAlert(displayName: displayName, port: pc.port, log: tail)
                    }
                }
                self.failureHandled.remove(pcID)
                self.ignoredExitIDs.remove(pcID)
            }
        }

        do {
            try process.run()
        } catch {
            try? logHandle.close()
            cleanupAskpass(for: pc.id)
            lastError = AppAlert(title: L10n.t("无法启动 sdl-freerdp"), message: error.localizedDescription)
            return
        }

        if let data = (password + "\n").data(using: .utf8) {
            inputPipe.fileHandleForWriting.write(data)
        }
        try? inputPipe.fileHandleForWriting.close()

        processes[pc.id] = process
        logHandles[pc.id] = logHandle
        logURLs[pc.id] = logURL
        activeSessionIDs.insert(pc.id)
        startFailureMonitor(pcID: pc.id, logURL: logURL, displayName: displayName, port: pc.port)

        if let index = pcs.firstIndex(where: { $0.id == pc.id }) {
            pcs[index].lastConnected = Date()
            pcs[index].visitCount = pcs[index].visitCountValue + 1
        }
    }

    private func startFailureMonitor(pcID: UUID, logURL: URL, displayName: String, port: Int) {
        let started = Date()
        let timer = Timer(timeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.failureHandled.contains(pcID) {
                    self.monitors[pcID]?.invalidate()
                    self.monitors[pcID] = nil
                    return
                }
                guard let running = self.processes[pcID], running.isRunning else {
                    self.monitors[pcID]?.invalidate()
                    self.monitors[pcID] = nil
                    return
                }
                if Date().timeIntervalSince(started) > 60 {
                    self.monitors[pcID]?.invalidate()
                    self.monitors[pcID] = nil
                    return
                }
                // A pending certificate prompt is handled by the app alert, not
                // as a connection failure.
                let certFile = self.logsDirectory.appendingPathComponent("\(pcID.uuidString).cert")
                if FileManager.default.fileExists(atPath: certFile.path) {
                    self.monitors[pcID]?.invalidate()
                    self.monitors[pcID] = nil
                    return
                }

                let tail = self.logTail(at: logURL, maxLines: 40)
                guard self.looksLikeFailure(tail) else { return }

                self.failureHandled.insert(pcID)
                self.monitors[pcID]?.invalidate()
                self.monitors[pcID] = nil
                self.activeSessionIDs.remove(pcID)
                self.lastError = self.failureAlert(
                    displayName: displayName,
                    port: port,
                    log: tail.isEmpty ? L10n.t("sdl-freerdp 报告连接失败") : tail
                )
                if running.isRunning {
                    running.terminate()
                }
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        monitors[pcID] = timer
    }

    func failureAlert(displayName: String, port: Int, log: String) -> AppAlert {
        let lower = log.lowercased()

        if lower.contains("host key verification failed") {
            return AppAlert(
                title: L10n.f("%@ 的证书已变化", displayName),
                message: L10n.t("如果这是你自己的电脑，编辑这台 PC，点“清除此电脑的证书缓存”，或把证书策略改为“忽略证书错误”。"),
                showLogs: false
            )
        }

        if lower.contains("logon failure") || lower.contains("authentication failure")
            || lower.contains("nla authentication failed") || lower.contains("errconnect_authentication_failed")
            || lower.contains("errconnect_logon_failure") || lower.contains("errconnect_password")
            || lower.contains("errconnect_account") {
            return AppAlert(
                title: L10n.f("%@ 登录失败", displayName),
                message: L10n.t("用户名或密码不正确，或者该账户不允许远程登录。"),
                showLogs: false
            )
        }

        if lower.contains("connection refused") {
            return AppAlert(
                title: L10n.f("无法连接到 %@", displayName),
                message: L10n.f("目标端口 %ld 没有接受连接。请确认远程桌面已开启、端口正确，并且防火墙已放行。", port),
                showLogs: true
            )
        }

        if lower.contains("license connection sequence aborted") || lower.contains("state_run_failed")
            || lower.contains("errconnect_connect_transport_failed") || lower.contains("freerdp_post_connect failed") {
            return AppAlert(
                title: L10n.f("%@ 连接被服务器中止", displayName),
                message: L10n.t("服务器在 RDP 许可/传输阶段中止了连接。请确认目标是 Windows 专业版/企业版或 Windows Server，远程桌面许可和会话限制正常。"),
                showLogs: true
            )
        }

        if lower.contains("couldn't get socket ip address") || lower.contains("connectlayer")
            || lower.contains("failed to connect") || lower.contains("errconnect_connect_failed")
            || lower.contains("timeout") {
            return AppAlert(
                title: L10n.f("连接 %@ 超时", displayName),
                message: L10n.f("请检查 IP、端口 %ld、防火墙和网络；广域网还需要端口映射、VPN 或内网穿透。", port),
                showLogs: true
            )
        }

        if lower.contains("tls") || lower.contains("certificate") {
            return AppAlert(
                title: L10n.f("%@ 的 TLS 握手失败", displayName),
                message: L10n.f("确认端口 %ld 是 RDP 端口；也可以尝试把证书策略改为“忽略证书错误”。", port),
                showLogs: true
            )
        }

        if lower.contains("name lookup") || lower.contains("dns") || lower.contains("not found") {
            return AppAlert(
                title: L10n.f("找不到 %@", displayName),
                message: L10n.t("请检查 IP 或主机名是否正确，以及当前网络能否访问它。"),
                showLogs: true
            )
        }

        return AppAlert(
            title: L10n.f("连接 %@ 失败", displayName),
            message: L10n.t("请检查网络和远程桌面设置；详细原因可以查看日志。"),
            showLogs: true
        )
    }

    func looksLikeFailure(_ text: String) -> Bool {
        let lower = text.lowercased()
        let markers = [
            "failed to connect",
            "errconnect_connect_failed",
            "errconnect_connect_transport_failed",
            "errconnect_authentication_failed",
            "errconnect_logon_failure",
            "errconnect_password_expired",
            "errconnect_account_disabled",
            "errconnect_account_locked_out",
            "errconnect_account_expired",
            "errconnect_password_must_change",
            "errconnect_no_such_user",
            "authentication failure",
            "logon failure",
            "nla authentication failed",
            "license connection sequence aborted",
            "state_run_failed",
            "freerdp_post_connect failed",
            "connection refused"
        ]
        return markers.contains { lower.contains($0) }
    }

    private func makeAskpass(pcID: UUID, password: String) -> AskpassArtifacts? {
        let fileManager = FileManager.default
        let directory = fileManager.temporaryDirectory
            .appendingPathComponent("LanRDP-\(pcID.uuidString)", isDirectory: true)
        let passwordURL = directory.appendingPathComponent("password")
        let scriptURL = directory.appendingPathComponent("askpass.sh")

        do {
            try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
            try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: directory.path)
            try password.write(to: passwordURL, atomically: true, encoding: .utf8)
            try fileManager.setAttributes([.posixPermissions: 0o600], ofItemAtPath: passwordURL.path)
            let script = "#!/bin/sh\ncat '\(passwordURL.path)'\n"
            try script.write(to: scriptURL, atomically: true, encoding: .utf8)
            try fileManager.setAttributes([.posixPermissions: 0o700], ofItemAtPath: scriptURL.path)
            return AskpassArtifacts(directory: directory, script: scriptURL)
        } catch {
            try? fileManager.removeItem(at: directory)
            return nil
        }
    }

    private func cleanupAskpass(for pcID: UUID) {
        guard let artifacts = askpassArtifacts.removeValue(forKey: pcID) else { return }
        try? FileManager.default.removeItem(at: artifacts.directory)
    }

    private func logTail(at url: URL, maxLines: Int = 14) -> String {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return "" }
        let lines = text
            .split(separator: "\n", omittingEmptySubsequences: true)
            .suffix(maxLines)
            .joined(separator: "\n")
        if lines.count > 1600 {
            return String(lines.suffix(1600))
        }
        return lines
    }

    func openConfigFolder() {
        NSWorkspace.shared.open(configDirectory)
    }

    func openLogsFolder() {
        NSWorkspace.shared.open(logsDirectory)
    }
}
