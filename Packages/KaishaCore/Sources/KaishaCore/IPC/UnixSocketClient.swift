import Darwin
import Foundation

/// One-shot sender used by `kaisha-bridge`: connect, write one frame, close — all within a
/// deadline. Every failure (app not running, timeout, broken pipe) returns false silently.
public enum UnixSocketClient {
    @discardableResult
    public static func send(_ frame: Data, to path: String, deadline: Duration = .milliseconds(150)) -> Bool {
        let start = ContinuousClock.now
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return false }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: bytes)
            buffer[bytes.count] = 0
        }
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)

        // A full listen backlog (a burst of events) fails fast — ECONNREFUSED on macOS, EAGAIN
        // elsewhere — so retry within the deadline, each time on a fresh socket (a socket's state
        // after a failed connect is unspecified). ENOENT (no socket file) means Kaisha isn't
        // running: give up at once. A stale socket left by a crash also refuses; that just costs
        // the deadline, which the bridge's own budget caps.
        var fd: Int32 = -1
        defer { if fd >= 0 { close(fd) } }
        while true {
            fd = socket(AF_UNIX, SOCK_STREAM, 0)
            guard fd >= 0 else { return false }
            var noSigPipe: Int32 = 1
            setsockopt(fd, SOL_SOCKET, SO_NOSIGPIPE, &noSigPipe, socklen_t(MemoryLayout<Int32>.size))
            _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
            let connected = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
                }
            }
            if connected == 0 { break }
            let code = errno
            if code == EINPROGRESS {
                guard wait(fd, for: Int16(POLLOUT), until: start + deadline) else { return false }
                var error: Int32 = 0
                var length = socklen_t(MemoryLayout<Int32>.size)
                guard getsockopt(fd, SOL_SOCKET, SO_ERROR, &error, &length) == 0, error == 0 else { return false }
                break
            }
            close(fd)
            fd = -1
            guard [EAGAIN, EINTR, ECONNREFUSED].contains(code), ContinuousClock.now < start + deadline else {
                return false
            }
            usleep(2_000)
        }

        var offset = 0
        while offset < frame.count {
            let written = frame.withUnsafeBytes { buffer in
                write(fd, buffer.baseAddress?.advanced(by: offset), frame.count - offset)
            }
            if written > 0 {
                offset += written
            } else if written < 0, errno == EAGAIN || errno == EINTR {
                guard wait(fd, for: Int16(POLLOUT), until: start + deadline) else { return false }
            } else {
                return false
            }
        }
        return true
    }

    /// Whether something is accepting connections at `path` (for `doctor`); sends nothing.
    public static func canConnect(to path: String) -> Bool {
        let fd = socket(AF_UNIX, SOCK_STREAM, 0)
        guard fd >= 0 else { return false }
        defer { close(fd) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        let bytes = Array(path.utf8)
        guard bytes.count < MemoryLayout.size(ofValue: address.sun_path) else { return false }
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: bytes)
            buffer[bytes.count] = 0
        }
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size)) == 0
            }
        }
    }

    private static func wait(_ fd: Int32, for events: Int16, until deadline: ContinuousClock.Instant) -> Bool {
        let remaining = ContinuousClock.now.duration(to: deadline)
        let milliseconds = Int32(
            clamping: remaining.components.seconds * 1000 + remaining.components.attoseconds / 1_000_000_000_000_000)
        guard milliseconds > 0 else { return false }
        var descriptor = pollfd(fd: fd, events: events, revents: 0)
        return poll(&descriptor, 1, milliseconds) == 1 && descriptor.revents & events != 0
    }
}
