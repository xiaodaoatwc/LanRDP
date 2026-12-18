import Foundation
import FileProvider
import UniformTypeIdentifiers

/// File Provider extension that exposes the remote session's clipboard files as
/// dataless placeholders. The system calls `fetchContents` only when Finder (or an
/// app) actually reads/copies the file, so the download starts at paste time.
let fpAppGroup = "group.com.lanrdp.app"

func fpGroupURL() -> URL? {
    FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: fpAppGroup)
}

func fpClipboardDir() -> URL? {
    fpGroupURL()?.appendingPathComponent("clipboard", isDirectory: true)
}

func fpManifestURL() -> URL? {
    fpClipboardDir()?.appendingPathComponent("manifest.json")
}

func fpItems(_ generation: Int, _ items: [FPRemoteItem]) -> FPRemoteManifest {
    FPRemoteManifest(generation: generation, items: items)
}

struct FPRemoteItem: Codable {
    let id: Int
    let path: String
    let name: String
    let size: UInt64
    let dir: Bool
    let parent: String
}

struct FPRemoteManifest: Codable {
    let generation: Int
    let items: [FPRemoteItem]
}

func fpLoadManifest() -> FPRemoteManifest? {
    guard let url = fpManifestURL(), let data = try? Data(contentsOf: url) else { return nil }
    return try? JSONDecoder().decode(FPRemoteManifest.self, from: data)
}

func fpPathHash(_ path: String) -> String {
    var h: UInt64 = 1469598103934665603
    for b in path.utf8 {
        h ^= UInt64(b)
        h = h &* 1099511628211
    }
    return String(h, radix: 16)
}

func fpItemIdentifier(path: String) -> NSFileProviderItemIdentifier {
    NSFileProviderItemIdentifier("p-\(fpPathHash(path))")
}

func fpItemForIdentifier(_ identifier: NSFileProviderItemIdentifier,
                         manifest: FPRemoteManifest) -> FPRemoteItem? {
    let s = identifier.rawValue
    guard s.hasPrefix("p-") else { return nil }
    let hash = String(s.dropFirst(2))
    return manifest.items.first { fpPathHash($0.path) == hash }
}

func fpPathForIdentifier(_ identifier: NSFileProviderItemIdentifier,
                         manifest: FPRemoteManifest) -> String? {
    fpItemForIdentifier(identifier, manifest: manifest)?.path
}

func fpMakeItem(_ item: FPRemoteItem, _ manifest: FPRemoteManifest) -> FPExtensionItem {
    let parent: NSFileProviderItemIdentifier =
        item.parent.isEmpty ? .rootContainer : fpItemIdentifier(path: item.parent)
    return FPExtensionItem(identifier: fpItemIdentifier(path: item.path), parent: parent,
                           name: item.name, size: item.size, isDirectory: item.dir,
                           generation: manifest.generation)
}

func fpChildren(_ manifest: FPRemoteManifest?, parentPath: String) -> [NSFileProviderItem] {
    guard let manifest else { return [] }
    return manifest.items
        .filter { $0.parent == parentPath }
        .map { fpMakeItem($0, manifest) }
}

func fpLastIDsURL() -> URL? {
    fpClipboardDir()?.appendingPathComponent("last_ids.json")
}

func fpLoadLastIDs() -> [String] {
    guard let url = fpLastIDsURL(), let data = try? Data(contentsOf: url),
          let ids = try? JSONDecoder().decode([String].self, from: data) else { return [] }
    return ids
}

func fpSaveLastIDs(_ ids: [String]) {
    guard let url = fpLastIDsURL(), let data = try? JSONEncoder().encode(ids) else { return }
    try? data.write(to: url, options: .atomic)
}

final class FPExtensionItem: NSObject, NSFileProviderItem {
    let itemIdentifier: NSFileProviderItemIdentifier
    let parentItemIdentifier: NSFileProviderItemIdentifier
    let filename: String
    let contentType: UTType
    let documentSize: NSNumber?
    let capabilities: NSFileProviderItemCapabilities
    let contentPolicyValue: NSFileProviderContentPolicy
    let contentVersion: Data
    let metadataVersion: Data
    var itemVersion: NSFileProviderItemVersion {
        NSFileProviderItemVersion(contentVersion: contentVersion, metadataVersion: metadataVersion)
    }
    override var description: String { "FPExtensionItem(\(itemIdentifier.rawValue), \(filename))" }

    init(identifier: NSFileProviderItemIdentifier, parent: NSFileProviderItemIdentifier,
         name: String, size: UInt64?, isDirectory: Bool, generation: Int = 0) {
        self.itemIdentifier = identifier
        self.parentItemIdentifier = parent
        self.filename = name
        if isDirectory {
            self.contentType = .folder
        } else {
            let ext = (name as NSString).pathExtension
            self.contentType = ext.isEmpty ? .data : (UTType(filenameExtension: ext) ?? .data)
        }
        self.documentSize = size.map { NSNumber(value: $0) }
        self.capabilities = isDirectory ? [.allowsContentEnumerating] : [.allowsReading, .allowsWriting]
        self.contentPolicyValue = isDirectory ? .inherited : .downloadLazily
        self.contentVersion = Data("\(name)-\(size ?? 0)-\(generation)".utf8)
        self.metadataVersion = Data("\(generation)".utf8)
    }

    var contentPolicy: NSFileProviderContentPolicy { contentPolicyValue }
    var isUploaded: Bool { true }
}

final class FPRootEnumerator: NSObject, NSFileProviderEnumerator {
    let container: NSFileProviderItemIdentifier
    init(container: NSFileProviderItemIdentifier) { self.container = container }
    func invalidate() {}

    private func allItems(_ manifest: FPRemoteManifest?) -> [NSFileProviderItem] {
        guard let manifest else { return [] }
        return manifest.items.map { fpMakeItem($0, manifest) }
    }

    func enumerateItems(for observer: NSFileProviderEnumerationObserver, startingAt page: NSFileProviderPage) {
        let manifest = fpLoadManifest()
        let items: [NSFileProviderItem]
        if container == .workingSet {
            items = allItems(manifest)
        } else if container == .rootContainer {
            items = fpChildren(manifest, parentPath: "")
        } else if let manifest, let path = fpPathForIdentifier(container, manifest: manifest) {
            items = fpChildren(manifest, parentPath: path)
        } else {
            items = []
        }
        observer.didEnumerate(items)
        observer.finishEnumerating(upTo: nil)
    }

    func enumerateChanges(for observer: NSFileProviderChangeObserver, from anchor: NSFileProviderSyncAnchor) {
        let manifest = fpLoadManifest()
        let gen = manifest?.generation ?? 0
        let anchorGen = Int(String(data: anchor.rawValue, encoding: .utf8) ?? "") ?? -1
        let newAnchor = NSFileProviderSyncAnchor(Data(String(gen).utf8))
        if anchorGen == gen {
            observer.finishEnumeratingChanges(upTo: newAnchor, moreComing: false)
            return
        }
        let items = allItems(manifest)
        let newIDs = items.map { $0.itemIdentifier.rawValue }
        let oldIDs = fpLoadLastIDs()
        let removed = oldIDs.filter { !newIDs.contains($0) }.map { NSFileProviderItemIdentifier($0) }
        if !removed.isEmpty {
            observer.didDeleteItems(withIdentifiers: removed)
        }
        observer.didUpdate(items)
        fpSaveLastIDs(newIDs)
        observer.finishEnumeratingChanges(upTo: newAnchor, moreComing: false)
    }

    func currentSyncAnchor(completionHandler: @escaping (NSFileProviderSyncAnchor?) -> Void) {
        let gen = fpLoadManifest()?.generation ?? 0
        completionHandler(NSFileProviderSyncAnchor(Data(String(gen).utf8)))
    }
}

@objc(LanRDPFileProviderExtension)
final class LanRDPFileProviderExtension: NSObject, NSFileProviderReplicatedExtension {
    let domain: NSFileProviderDomain

    required init(domain: NSFileProviderDomain) {
        self.domain = domain
        super.init()
    }

    func invalidate() {}

    func item(for identifier: NSFileProviderItemIdentifier, request: NSFileProviderRequest,
              completionHandler: @escaping (NSFileProviderItem?, Error?) -> Void) -> Progress {
        let p = Progress(totalUnitCount: 1)
        if identifier == .rootContainer {
            completionHandler(FPExtensionItem(identifier: .rootContainer, parent: .rootContainer,
                                              name: "LanRDP", size: nil, isDirectory: true), nil)
            p.completedUnitCount = 1
            return p
        }
        if let manifest = fpLoadManifest(),
           let item = fpItemForIdentifier(identifier, manifest: manifest) {
            completionHandler(fpMakeItem(item, manifest), nil)
        } else {
            completionHandler(nil, NSError(domain: NSFileProviderErrorDomain,
                                           code: NSFileProviderError.noSuchItem.rawValue,
                                           userInfo: nil))
        }
        p.completedUnitCount = 1
        return p
    }

    func fetchContents(for itemIdentifier: NSFileProviderItemIdentifier,
                       version requestedVersion: NSFileProviderItemVersion?,
                       request: NSFileProviderRequest,
                       completionHandler: @escaping (URL?, NSFileProviderItem?, Error?) -> Void) -> Progress {
        let progress = Progress(totalUnitCount: 100)
        guard let manifest = fpLoadManifest(),
              let item = fpItemForIdentifier(itemIdentifier, manifest: manifest),
              !item.dir,
              let clipDir = fpClipboardDir() else {
            completionHandler(nil, nil, NSError(domain: NSFileProviderErrorDomain,
                                                code: NSFileProviderError.noSuchItem.rawValue,
                                                userInfo: nil))
            return progress
        }
        let extItem = fpMakeItem(item, manifest)

        let requestID = UUID().uuidString
        let requestsDir = clipDir.appendingPathComponent("requests", isDirectory: true)
        let responsesDir = clipDir.appendingPathComponent("responses", isDirectory: true)
        let downloadsDir = clipDir.appendingPathComponent("downloads", isDirectory: true)
        let fm = FileManager.default
        try? fm.createDirectory(at: requestsDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: responsesDir, withIntermediateDirectories: true)
        try? fm.createDirectory(at: downloadsDir, withIntermediateDirectories: true)

        let reqURL = requestsDir.appendingPathComponent("\(requestID).json")
        let payload: [String: Any] = ["id": requestID, "index": item.id, "name": item.name]
        guard let reqData = try? JSONSerialization.data(withJSONObject: payload, options: []),
              (try? reqData.write(to: reqURL, options: .atomic)) != nil else {
            completionHandler(nil, extItem, NSError(domain: NSFileProviderErrorDomain,
                                                    code: NSFileProviderError.serverUnreachable.rawValue,
                                                    userInfo: nil))
            return progress
        }

        let respURL = responsesDir.appendingPathComponent("\(requestID).json")
        DispatchQueue.global(qos: .userInitiated).async {
            let deadline = Date().addingTimeInterval(600)
            var contentPath: String?
            while Date() < deadline {
                if let data = try? Data(contentsOf: respURL),
                   let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    if (obj["ok"] as? Bool) == true, let path = obj["path"] as? String {
                        contentPath = path
                    }
                    try? fm.removeItem(at: respURL)
                    break
                }
                usleep(50_000)
            }
            try? fm.removeItem(at: reqURL)

            DispatchQueue.main.async {
                progress.completedUnitCount = 100
                if let contentPath, fm.fileExists(atPath: contentPath) {
                    completionHandler(URL(fileURLWithPath: contentPath), extItem, nil)
                } else {
                    completionHandler(nil, extItem, NSError(domain: NSFileProviderErrorDomain,
                                                            code: NSFileProviderError.serverUnreachable.rawValue,
                                                            userInfo: nil))
                }
            }
        }
        return progress
    }

    func createItem(basedOn itemTemplate: NSFileProviderItem, fields: NSFileProviderItemFields,
                    contents url: URL?, options: NSFileProviderCreateItemOptions,
                    request: NSFileProviderRequest,
                    completionHandler: @escaping (NSFileProviderItem?, NSFileProviderItemFields, Bool, Error?) -> Void) -> Progress {
        let p = Progress(totalUnitCount: 1)
        completionHandler(nil, [], false, NSError(domain: NSFileProviderErrorDomain,
                                                  code: NSFileProviderError.notAuthenticated.rawValue,
                                                  userInfo: nil))
        p.completedUnitCount = 1
        return p
    }

    func modifyItem(_ item: NSFileProviderItem, baseVersion version: NSFileProviderItemVersion,
                    changedFields: NSFileProviderItemFields, contents newContents: URL?,
                    options: NSFileProviderModifyItemOptions, request: NSFileProviderRequest,
                    completionHandler: @escaping (NSFileProviderItem?, NSFileProviderItemFields, Bool, Error?) -> Void) -> Progress {
        let p = Progress(totalUnitCount: 1)
        if newContents != nil {
            // Remote clipboard files are read-only; content edits are not supported.
            completionHandler(nil, [], false, NSError(domain: NSFileProviderErrorDomain,
                                                      code: NSFileProviderError.notAuthenticated.rawValue,
                                                      userInfo: nil))
        } else {
            // The app clears the immutable flag on placeholders; acknowledge that
            // metadata-only change instead of failing (which stalled the download).
            completionHandler(item, [], false, nil)
        }
        p.completedUnitCount = 1
        return p
    }

    func deleteItem(identifier: NSFileProviderItemIdentifier, baseVersion version: NSFileProviderItemVersion,
                    options: NSFileProviderDeleteItemOptions, request: NSFileProviderRequest,
                    completionHandler: @escaping (Error?) -> Void) -> Progress {
        let p = Progress(totalUnitCount: 1)
        completionHandler(NSError(domain: NSFileProviderErrorDomain,
                                  code: NSFileProviderError.notAuthenticated.rawValue,
                                  userInfo: nil))
        p.completedUnitCount = 1
        return p
    }

    func enumerator(for containerItemIdentifier: NSFileProviderItemIdentifier,
                    request: NSFileProviderRequest) throws -> NSFileProviderEnumerator {
        return FPRootEnumerator(container: containerItemIdentifier)
    }
}
