import AppKit
import Foundation

enum ClipLog {
    static var path = "/tmp/lanrdp-clipboard.log"
    static func log(_ msg: String) {
        let line = "\(Int(Date().timeIntervalSince1970 * 1000)) \(msg)\n"
        if let h = FileHandle(forWritingAtPath: path) {
            h.seekToEndOfFile()
            h.write(Data(line.utf8))
            h.closeFile()
        } else {
            try? Data(line.utf8).write(to: URL(fileURLWithPath: path))
        }
    }
}

/// Bridges the remote file clipboard between sdl-freerdp and this app.
///
/// sdl-freerdp reports remote file offers over a unix socket instead of putting
/// `public.file-url` items on the pasteboard itself. macOS resolves such items as
/// soon as they are written (`resolveLocalPromisedData`), which downloaded the whole
/// remote file without a paste. Here the app writes real file URLs that point to
/// local placeholder files; a `NSFilePresenter` fills the placeholder only when
/// Finder starts a coordinated read — i.e. when the user actually pastes.
final class ClipboardBridge {
    struct Item {
        let index: Int
        let relativePath: String
        let size: UInt64
        let isDir: Bool
    }

    let path: String
    private(set) var sessionUUID: String?
    /// Called (off the main thread) when a complete file offer has been received.
    var onFiles: (([Item]) -> Void)?

    private let lock = NSLock()
    private var listenFD: Int32 = -1
    private var connFD: Int32 = -1
    private var pending: [Item] = []
    private var expectedItems = 0
    private var waiters: [Int: (String?) -> Void] = [:]
    private var results: [Int: String] = [:]
    private var stopped = false

    init?(id: UUID) {
        path = "/tmp/LanRDP-clip-\(getpid())-\(id.uuidString.prefix(8)).sock"
        unlink(path)

        listenFD = socket(AF_UNIX, SOCK_STREAM, 0)
        guard listenFD >= 0 else { return nil }

        var addr = sockaddr_un()
        addr.sun_family = sa_family_t(AF_UNIX)
        let maxLen = MemoryLayout.size(ofValue: addr.sun_path)
        path.withCString { cs in
            withUnsafeMutablePointer(to: &addr.sun_path) { ptr in
                ptr.withMemoryRebound(to: CChar.self, capacity: maxLen) { dst in
                    strncpy(dst, cs, maxLen - 1)
                }
            }
        }
        let len = socklen_t(MemoryLayout<sockaddr_un>.size)
        let rc = withUnsafePointer(to: &addr) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { bind(listenFD, $0, len) }
        }
        guard rc == 0, listen(listenFD, 1) == 0 else {
            close(listenFD)
            listenFD = -1
            return nil
        }
    }

    deinit { stop() }

    func start() {
        let t = Thread { [weak self] in self?.acceptLoop() }
        t.name = "LanRDP clipboard accept"
        t.start()
    }

    func stop() {
        lock.lock()
        if stopped { lock.unlock(); return }
        stopped = true
        let lfd = listenFD
        let cfd = connFD
        listenFD = -1
        connFD = -1
        lock.unlock()
        if cfd >= 0 { close(cfd) }
        if lfd >= 0 { close(lfd) }
        unlink(path)
    }

    func fetch(index: Int, timeout: TimeInterval = 300) -> String? {
        let sem = DispatchSemaphore(value: 0)
        lock.lock()
        let fd = connFD
        if fd < 0 { lock.unlock(); return nil }
        waiters[index] = { [weak self] path in
            guard let self else { return }
            self.lock.lock()
            if let path { self.results[index] = path }
            self.waiters[index] = nil
            self.lock.unlock()
            sem.signal()
        }
        lock.unlock()

        let cmd = "FETCH\t\(index)\n"
        cmd.withCString { cs in _ = send(fd, cs, strlen(cs), 0) }
        if sem.wait(timeout: .now() + timeout) == .timedOut {
            lock.lock()
            waiters[index] = nil
            lock.unlock()
            return nil
        }
        lock.lock()
        let result = results.removeValue(forKey: index)
        lock.unlock()
        return result
    }

    private func acceptLoop() {
        let lfd = listenFD
        guard lfd >= 0 else { return }
        let fd = accept(lfd, nil, nil)
        guard fd >= 0 else { return }
        lock.lock()
        if stopped { lock.unlock(); close(fd); return }
        connFD = fd
        lock.unlock()

        var buffer = Data()
        var chunk = [UInt8](repeating: 0, count: 8192)
        while true {
            let n = recv(fd, &chunk, chunk.count, 0)
            if n <= 0 { break }
            buffer.append(chunk, count: n)
            while let nl = buffer.firstIndex(of: 0x0A) {
                let lineData = buffer[..<nl]
                buffer.removeSubrange(...nl)
                if let line = String(data: lineData, encoding: .utf8) { handle(line: line) }
            }
        }
    }

    private func handle(line: String) {
        let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
        guard let cmd = parts.first else { return }
        switch cmd {
        case "SESSION":
            guard parts.count >= 2 else { return }
            lock.lock()
            sessionUUID = parts[1]
            lock.unlock()
        case "FILES":
            guard parts.count >= 2, let n = Int(parts[1]) else { return }
            ClipLog.log("FILES \(n)")
            lock.lock()
            expectedItems = n
            pending.removeAll()
            lock.unlock()
            if n == 0 { onFiles?([]) }
        case "ITEM":
            guard parts.count >= 5,
                  let i = Int(parts[1]),
                  let size = UInt64(parts[3]) else { return }
            let item = Item(index: i, relativePath: parts[2], size: size, isDir: parts[4] == "1")
            ClipLog.log("ITEM \(i) \(parts[2]) size=\(size) dir=\(parts[4])")
            lock.lock()
            pending.removeAll { $0.index == i }
            pending.append(item)
            pending.sort { $0.index < $1.index }
            let complete = expectedItems > 0 && pending.count == expectedItems
            let snapshot = complete ? pending : []
            if complete { expectedItems = 0 }
            lock.unlock()
            if complete { ClipLog.log("BATCH complete \(snapshot.count)"); onFiles?(snapshot) }
        case "PATH":
            guard parts.count >= 3, let i = Int(parts[1]) else { return }
            let path = parts[2].isEmpty ? nil : parts[2]
            ClipLog.log("PATH \(i) -> \(path ?? "<nil>")")
            lock.lock()
            let waiter = waiters[i]
            lock.unlock()
            waiter?(path)
        default:
            break
        }
    }
}
