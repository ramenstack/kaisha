import Darwin
import Foundation
import Synchronization

/// Write-only Unix domain socket listener for the ingest path (PRD §12.1, §13.1 Flow A).
/// - The parent directory is `0700` and owned by us; the socket is created under `umask 077`.
/// - Every connection's peer uid is checked with `getpeereid`.
/// - Each connection carries one length-prefixed frame and is closed. Nothing is ever written back,
///   so callers can't probe validation.
public final class UnixSocketServer: Sendable {
    public struct Stats: Sendable, Equatable {
        public var frames = 0
        public var rejectedPeers = 0
        public var oversized = 0
        public var incomplete = 0
    }

    public enum ServerError: Error, Equatable {
        case pathTooLong
        case unsafeDirectory(String)
        case existingNonSocket
        case system(String, Int32)
    }

    public let socketURL: URL
    private let peerAllowed: @Sendable (uid_t) -> Bool
    private let maxBody: Int
    private let readTimeout: TimeInterval
    private let state = Mutex(ServerState())
    private let acceptQueue = DispatchQueue(label: "com.ianmapa.kaisha.ingest.accept", qos: .userInitiated)
    private let connectionQueue = DispatchQueue(
        label: "com.ianmapa.kaisha.ingest.connections", qos: .userInitiated, attributes: .concurrent)
    private let connectionSlots = DispatchSemaphore(value: 16)

    private struct ServerState: @unchecked Sendable {  // guarded by the Mutex; DispatchSource is thread-safe
        var listenFD: Int32 = -1
        var source: DispatchSourceRead?
        var stats = Stats()
    }

    public init(
        socketURL: URL, peerAllowed: @escaping @Sendable (uid_t) -> Bool = { $0 == getuid() },
        maxBody: Int = Frame.maxBodyBytes, readTimeout: TimeInterval = 0.25
    ) {
        self.socketURL = socketURL
        self.peerAllowed = peerAllowed
        self.maxBody = maxBody
        self.readTimeout = readTimeout
    }

    public var stats: Stats { state.withLock { $0.stats } }

    /// Binds and starts accepting. `onFrame` receives each valid-length body on a background queue.
    public func start(onFrame: @escaping @Sendable (Data) -> Void) throws {
        try Self.prepareDirectory(socketURL.deletingLastPathComponent())
        try Self.removeStaleSocket(at: socketURL.path)

        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { throw ServerError.system("socket", errno) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let pathBytes = Array(socketURL.path.utf8)
        guard pathBytes.count < MemoryLayout.size(ofValue: address.sun_path) else {
            close(fd)
            throw ServerError.pathTooLong
        }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: pathBytes)
            buffer[pathBytes.count] = 0
        }
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)

        let previousMask = umask(0o077)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        umask(previousMask)
        guard bound == 0 else {
            let code = errno
            close(fd)
            throw ServerError.system("bind", code)
        }
        chmod(socketURL.path, 0o600)
        guard listen(fd, SOMAXCONN) == 0 else {
            let code = errno
            close(fd)
            throw ServerError.system("listen", code)
        }
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)

        let source = DispatchSource.makeReadSource(fileDescriptor: fd, queue: acceptQueue)
        source.setEventHandler { [weak self] in self?.acceptPending(listenFD: fd, onFrame: onFrame) }
        source.setCancelHandler { close(fd) }
        state.withLock {
            $0.listenFD = fd
            $0.source = source
        }
        source.resume()
    }

    public func stop() {
        let source = state.withLock { state -> DispatchSourceRead? in
            defer {
                state.source = nil
                state.listenFD = -1
            }
            return state.source
        }
        guard let source else { return }
        source.cancel()
        try? Self.removeStaleSocket(at: socketURL.path)
    }

    // MARK: Connections

    private func acceptPending(listenFD: Int32, onFrame: @escaping @Sendable (Data) -> Void) {
        while true {
            let client = accept(listenFD, nil, nil)
            guard client >= 0 else { return }  // EAGAIN: drained
            var uid: uid_t = 0
            var gid: gid_t = 0
            guard getpeereid(client, &uid, &gid) == 0, peerAllowed(uid) else {
                close(client)
                state.withLock { $0.stats.rejectedPeers += 1 }
                continue
            }
            // Backpressure, not drops: a frame's priority is only known once it's read, so a busy
            // server waits briefly for a reader instead of closing a possibly critical event unread.
            // Only a reader stalled past the wait (e.g. a hostile slow writer) costs a connection.
            guard connectionSlots.wait(timeout: .now() + .milliseconds(500)) == .success else {
                close(client)
                state.withLock { $0.stats.incomplete += 1 }
                continue
            }
            connectionQueue.async { [weak self] in
                defer {
                    close(client)
                    self?.connectionSlots.signal()
                }
                self?.readFrame(from: client, onFrame: onFrame)
            }
        }
    }

    private func readFrame(from fd: Int32, onFrame: @Sendable (Data) -> Void) {
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) & ~O_NONBLOCK)
        var timeout = timeval(
            tv_sec: Int(readTimeout), tv_usec: Int32((readTimeout - Double(Int(readTimeout))) * 1_000_000))
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var noSigPipe: Int32 = 1
        setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))

        guard let header = Self.readExactly(fd, count: Frame.headerBytes) else {
            state.withLock { $0.stats.incomplete += 1 }
            return
        }
        guard let length = Frame.bodyLength(header: header, maxBody: maxBody) else {
            state.withLock { $0.stats.oversized += 1 }
            return
        }
        guard let body = Self.readExactly(fd, count: length) else {
            state.withLock { $0.stats.incomplete += 1 }
            return
        }
        state.withLock { $0.stats.frames += 1 }
        onFrame(body)
    }

    private static func readExactly(_ fd: Int32, count: Int) -> Data? {
        var data = Data(count: count)
        var offset = 0
        while offset < count {
            let read = data.withUnsafeMutableBytes { buffer in
                Darwin.read(fd, buffer.baseAddress?.advanced(by: offset), count - offset)
            }
            if read > 0 {
                offset += read
            } else if read < 0, errno == EINTR {
                continue
            } else {
                return nil  // EOF, timeout or error
            }
        }
        return data
    }

    // MARK: Filesystem safety

    static func prepareDirectory(_ directory: URL) throws {
        let path = directory.path
        var info = stat()
        if lstat(path, &info) != 0 {
            guard errno == ENOENT else { throw ServerError.system("lstat", errno) }
            try FileManager.default.createDirectory(
                at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            guard lstat(path, &info) == 0 else { throw ServerError.system("lstat", errno) }
        }
        guard info.st_mode & S_IFMT == S_IFDIR else { throw ServerError.unsafeDirectory("not a directory") }
        guard info.st_uid == getuid() else { throw ServerError.unsafeDirectory("owned by another user") }
        if info.st_mode & 0o777 != 0o700 { chmod(path, 0o700) }
    }

    static func removeStaleSocket(at path: String) throws {
        var info = stat()
        guard lstat(path, &info) == 0 else { return }
        guard info.st_mode & S_IFMT == S_IFSOCK, info.st_uid == getuid() else { throw ServerError.existingNonSocket }
        unlink(path)
    }
}
