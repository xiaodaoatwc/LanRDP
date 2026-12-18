import AppKit
import Darwin
import FileProvider
import Foundation

/// Owns the "Remote Files" File Provider domain. The remote clipboard offer is
/// written to a shared manifest; the extension exposes the files as dataless
/// placeholders and asks this object for the content only when Finder pastes.
final class FileProviderBridge {
    static let appGroup = "group.com.lanrdp.app"
    static let domainID = NSFileProviderDomainIdentifier("com.lanrdp.remote")
    static let extensionBundleID = "com.lanrdp.app.fileprovider"

    private let lock = NSLock()
    private var offerBridge: ClipboardBridge?
    private var offerUUID: String?
    private var rootURL: URL?
    private var domainReady = false
    private var started = false
    private var generation = 0
    private var stopped = false
    private var lastSignature = ""
    private var lastPublishTime = Date.distantPast
    private var currentEntries: [TreeEntry] = []
    private var topLevelCache: [Int: String] = [:]

    private let domain: NSFileProviderDomain
    private let publishQueue = DispatchQueue(label: "lanrdp.fileprovider.publish")
    private let watchQueue = DispatchQueue(label: "lanrdp.fileprovider.requests")
    private let flagsQueue = DispatchQueue(label: "lanrdp.fileprovider.flags")

    init() {
        let name = L10n.t("远端文件")
        domain = NSFileProviderDomain(identifier: Self.domainID, displayName: name)
    }

    var groupURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: Self.appGroup)
    }

    var clipboardDir: URL? {
        groupURL?.appendingPathComponent("clipboard", isDirectory: true)
    }

    func unregister(_ bridge: ClipboardBridge) {
        lock.lock()
        if offerBridge === bridge { offerBridge = nil }
        lock.unlock()
    }

    func offerSession() -> ClipboardBridge? {
        lock.lock()
        defer { lock.unlock() }
        return offerBridge
    }

    func start() {
        lock.lock()
        if started { lock.unlock(); return }
        started = true
        lock.unlock()
        watchQueue.async { [weak self] in self?.watchRequests() }
        flagsQueue.async { [weak self] in self?.watchPlaceholderFlags() }
        publishQueue.async { [weak self] in self?.ensureDomain() }
    }

    private func ensureDomain() {
        lock.lock()
        if domainReady, rootURL != nil { lock.unlock(); return }
        lock.unlock()

        let fm = FileManager.default
        let sem = DispatchSemaphore(value: 0)
        var exists = false
        NSFileProviderManager.getDomainsWithCompletionHandler { domains, _ in
            exists = domains.contains { $0.identifier == Self.domainID }
            sem.signal()
        }
        sem.wait()

        if !exists {
            for attempt in 0..<4 {
                let sem2 = DispatchSemaphore(value: 0)
                var added = false
                NSFileProviderManager.add(domain) { error in
                    if let error { ClipLog.log("addDomain error: \(error)") }
                    added = (error == nil)
                    sem2.signal()
                }
                sem2.wait()
                if added { break }
                if attempt == 0 { registerExtension() }
                sleep(1)
            }
        }

        if let manager = NSFileProviderManager(for: domain) {
            let sem3 = DispatchSemaphore(value: 0)
            manager.getUserVisibleURL(for: .rootContainer) { url, error in
                if let url {
                    self.lock.lock()
                    self.rootURL = url
                    self.lock.unlock()
                    ClipLog.log("FileProvider root: \(url.path)")
                } else {
                    ClipLog.log("FileProvider root error: \(error as Any)")
                }
                sem3.signal()
            }
            sem3.wait()
        }
        lock.lock()
        domainReady = true
        lock.unlock()
        _ = fm
    }

    private func registerExtension() {
        let appex = Bundle.main.bundleURL.appendingPathComponent("Contents/PlugIns/LanRDPFileProvider.appex")
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/usr/bin/pluginkit")
        task.arguments = ["-a", appex.path]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        try? task.run()
        task.waitUntilExit()
        ClipLog.log("pluginkit -a \(appex.path) rc=\(task.terminationStatus)")
    }

    /// Called when a session's client announces a remote file offer.
    func publish(items: [ClipboardBridge.Item], from bridge: ClipboardBridge) {
        publishQueue.async { [weak self] in self?.publishSync(items, from: bridge) }
    }

    /// The system creates dataless placeholders read-only and immutable (0400 + uchg).
    /// Finder preserves those attributes when pasting, which makes the pasted copy
    /// undeletable. Clear the immutable flag and allow the owner to write; the
    /// dataless flag stays, so reading still goes through the File Provider.
    private func makePlaceholderWritable(_ path: String, isDirectory: Bool = false) {
        var st = stat()
        if stat(path, &st) == 0 {
            let flags = st.st_flags & ~UInt32(UF_IMMUTABLE)
            if flags != st.st_flags {
                chflags(path, flags)
            }
        }
        _ = chmod(path, isDirectory ? 0o755 : 0o644)
    }

    private func sanitize(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/:")
        var out = name.components(separatedBy: invalid).joined(separator: "_")
        if out.isEmpty { out = "file" }
        return out
    }

    private struct TreeEntry {
        let index: Int
        let path: String   // sanitized full relative path ("a/b/c")
        let name: String   // last component
        let parent: String // parent path ("" for top-level)
        let size: UInt64
        let isDir: Bool
        let top: Int       // index of the top-level item this entry belongs to
        let rel: String    // path relative to the top-level item ("" for top-level)
    }

    private func treeEntries(_ items: [ClipboardBridge.Item]) -> [TreeEntry] {
        struct Raw {
            let index: Int
            let full: String
            let name: String
            let parent: String
            let size: UInt64
            let isDir: Bool
        }
        let raws = items.map { item in
            let comps = item.relativePath.split(separator: "/").map { sanitize(String($0)) }
            let full = comps.joined(separator: "/")
            let name = comps.last ?? "file"
            let parent = comps.dropLast().joined(separator: "/")
            return Raw(index: item.index, full: full, name: name, parent: parent,
                       size: item.size, isDir: item.isDir)
        }
        let topPaths = raws.filter { $0.parent.isEmpty }.map { $0.full }
        var topIndexByRoot: [String: Int] = [:]
        for (i, p) in topPaths.enumerated() { topIndexByRoot[p] = i }
        return raws.map { r in
            let comps = r.full.split(separator: "/")
            let root = comps.first.map(String.init) ?? r.full
            let top = topIndexByRoot[root] ?? 0
            let rel = r.parent.isEmpty ? "" : comps.dropFirst().joined(separator: "/")
            return TreeEntry(index: r.index, path: r.full, name: r.name, parent: r.parent,
                             size: r.size, isDir: r.isDir, top: top, rel: rel)
        }
    }

    private func publishSync(_ items: [ClipboardBridge.Item], from bridge: ClipboardBridge) {
        lock.lock()
        offerBridge = bridge
        offerUUID = bridge.sessionUUID
        lock.unlock()
        let signature = items.map { "\($0.index)|\($0.relativePath)|\($0.size)|\($0.isDir)" }
            .joined(separator: "\n")
        if signature == lastSignature, Date().timeIntervalSince(lastPublishTime) < 2.0 {
            ClipLog.log("duplicate offer ignored")
            return
        }
        lastSignature = signature
        lastPublishTime = Date()
        ensureDomain()
        guard let clip = clipboardDir else { return }
        let fm = FileManager.default
        try? fm.createDirectory(at: clip, withIntermediateDirectories: true)

        lock.lock()
        var gen = Int(Date().timeIntervalSince1970 * 1000)
        if gen <= generation { gen = generation + 1 }
        generation = gen
        lock.unlock()

        let entries = treeEntries(items)
        let manifest: [String: Any] = [
            "generation": gen,
            "items": entries.map { e in [
                "id": e.index,
                "path": e.path,
                "name": e.name,
                "size": e.size,
                "dir": e.isDir,
                "parent": e.parent,
            ] },
        ]
        if let data = try? JSONSerialization.data(withJSONObject: manifest, options: []),
           let url = clip.appendingPathComponent("manifest.json") as URL? {
            try? data.write(to: url, options: .atomic)
            ClipLog.log("manifest gen=\(gen) items=\(items.count)")
        }

        // Only clean really old downloads/responses: a fetch for the previous offer
        // may still be in flight while the new offer arrives.
        for sub in ["downloads", "responses"] {
            let dir = clip.appendingPathComponent(sub, isDirectory: true)
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            if let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey]) {
                for f in files {
                    if let d = (try? f.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate,
                       Date().timeIntervalSince(d) > 600 {
                        try? fm.removeItem(at: f)
                    }
                }
            }
        }
        lock.lock()
        currentEntries = entries
        topLevelCache.removeAll()
        lock.unlock()

        guard let manager = NSFileProviderManager(for: domain) else {
            ClipLog.log("no FileProviderManager")
            return
        }
        manager.signalEnumerator(for: .rootContainer) { error in
            if let error { ClipLog.log("signal root error \(error)") }
        }
        manager.signalEnumerator(for: .workingSet) { error in
            if let error { ClipLog.log("signal workingSet error \(error)") }
        }

        // Trigger enumeration by listing the domain, then wait for the placeholders.
        lock.lock()
        let root = rootURL
        lock.unlock()
        guard let root else {
            ClipLog.log("no FileProvider root URL")
            return
        }
        _ = try? fm.contentsOfDirectory(atPath: root.path)
        let tops = entries.filter { $0.parent.isEmpty }
        var urls: [NSURL] = []
        for e in tops {
            let candidate = root.appendingPathComponent(e.name)
            var appeared = false
            for attempt in 0..<60 {
                if fm.fileExists(atPath: candidate.path) {
                    appeared = true
                    makePlaceholderWritable(candidate.path, isDirectory: e.isDir)
                    break
                }
                if attempt % 10 == 0 { _ = try? fm.contentsOfDirectory(atPath: root.path) }
                usleep(50_000)
            }
            ClipLog.log("placeholder \(e.name) exists=\(appeared) dir=\(e.isDir)")
            urls.append(candidate as NSURL)
        }
        if urls.isEmpty {
            ClipLog.log("no file items in offer")
            return
        }
        lock.lock()
        let marker = offerUUID
        lock.unlock()
        DispatchQueue.main.async {
            let pb = NSPasteboard.general
            pb.clearContents()
            if let marker {
                pb.setString(marker, forType: NSPasteboard.PasteboardType("com.lanrdp.clipboard.session"))
            }
            let ok = pb.writeObjects(urls)
            ClipLog.log("pasteboard FileProvider write=\(ok) urls=\(urls.count) marker=\(marker != nil)")
        }
    }

    /// Finders copy keeps the source's mode/flags. The system marks dataless
    /// placeholders immutable (0400 + uchg); clear that continuously so a paste
    /// yields a normal file. The dataless flag stays, so reads still fetch content.
    private func watchPlaceholderFlags() {
        var lastChangeCount = NSPasteboard.general.changeCount
        while !stopped {
            let count = NSPasteboard.general.changeCount
            if count != lastChangeCount {
                lastChangeCount = count
                let types = NSPasteboard.general.types?.map { $0.rawValue } ?? []
                let hasOurFile = types.contains("public.file-url")
                ClipLog.log("pasteboard changed types=\(types) hasFileURL=\(hasOurFile)")
            }
            lock.lock()
            let root = rootURL
            lock.unlock()
            if let root,
               let enumerator = FileManager.default.enumerator(atPath: root.path) {
                for case let name as String in enumerator where !name.hasPrefix(".") {
                    let path = root.appendingPathComponent(name).path
                    var st = stat()
                    if stat(path, &st) == 0 {
                        let mode = st.st_mode & S_IFMT
                        if mode == S_IFREG || mode == S_IFDIR {
                            makePlaceholderWritable(path, isDirectory: mode == S_IFDIR)
                        }
                    }
                }
            }
            usleep(1_000_000)
        }
    }

    private func watchRequests() {
        guard let clip = clipboardDir else { return }
        let fm = FileManager.default
        let reqDir = clip.appendingPathComponent("requests", isDirectory: true)
        let respDir = clip.appendingPathComponent("responses", isDirectory: true)
        let downloads = clip.appendingPathComponent("downloads", isDirectory: true)
        try? fm.createDirectory(at: reqDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: respDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: downloads, withIntermediateDirectories: true)

        while !stopped {
            if let files = try? fm.contentsOfDirectory(at: reqDir, includingPropertiesForKeys: nil) {
                for url in files where url.pathExtension == "json" {
                    handleRequest(url, respDir: respDir, downloads: downloads)
                }
            }
            usleep(100_000)
        }
    }

    private func handleRequest(_ reqURL: URL, respDir: URL, downloads: URL) {
        guard let data = try? Data(contentsOf: reqURL),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let requestID = obj["id"] as? String,
              let index = obj["index"] as? Int,
              let name = obj["name"] as? String else {
            try? FileManager.default.removeItem(at: reqURL)
            return
        }
        try? FileManager.default.removeItem(at: reqURL)
        ClipLog.log("request id=\(requestID) index=\(index) name=\(name)")

        // The clipboard may have moved on to a new offer while this request was in flight.
        lock.lock()
        let entry = currentEntries.first { $0.index == index }
        let cached: String? = entry.flatMap { topLevelCache[$0.top] }
        lock.unlock()
        guard let entry else {
            ClipLog.log("request \(requestID) stale (entry \(index) gone)")
            writeResponse(respDir, id: requestID, ok: false, path: nil)
            return
        }

        // Download the whole top-level item once, then serve this file from it.
        let topPath: String
        if let cached { topPath = cached }
        else {
            let bridge = offerSession()
            guard let bridge, let fetched = bridge.fetch(index: entry.top) else {
                ClipLog.log("request \(requestID) top \(entry.top) fetch failed")
                writeResponse(respDir, id: requestID, ok: false, path: nil)
                return
            }
            ClipLog.log("request \(requestID) top \(entry.top) fetched \(fetched)")
            lock.lock()
            topLevelCache[entry.top] = fetched
            lock.unlock()
            topPath = fetched
        }

        let sourcePath = entry.rel.isEmpty ? topPath : (topPath as NSString).appendingPathComponent(entry.rel)
        let destDir = downloads.appendingPathComponent(requestID, isDirectory: true)
        let dest = destDir.appendingPathComponent(sanitize(entry.name))
        do {
            try FileManager.default.createDirectory(at: destDir, withIntermediateDirectories: true)
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.copyItem(atPath: sourcePath, toPath: dest.path)
            writeResponse(respDir, id: requestID, ok: true, path: dest.path)
        } catch {
            ClipLog.log("request \(requestID) copy error \(error)")
            writeResponse(respDir, id: requestID, ok: false, path: nil)
        }
    }

    private func writeResponse(_ dir: URL, id: String, ok: Bool, path: String?) {
        var obj: [String: Any] = ["ok": ok]
        if let path { obj["path"] = path }
        if let data = try? JSONSerialization.data(withJSONObject: obj, options: []) {
            try? data.write(to: dir.appendingPathComponent("\(id).json"), options: .atomic)
        }
    }
}
