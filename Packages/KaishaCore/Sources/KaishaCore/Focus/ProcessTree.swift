import Darwin
import Foundation

/// Read-only view of the process table for click-to-focus (FR-23).
public protocol ProcessTree: Sendable {
    func parent(of pid: Int32) -> Int32?
    /// `/dev/ttysNNN` the process is attached to, if any.
    func tty(of pid: Int32) -> String?
}

/// `sysctl(KERN_PROC_PID)` — no subprocesses, no shell.
public struct DarwinProcessTree: ProcessTree {
    public init() {}

    public func parent(of pid: Int32) -> Int32? {
        guard let info = Self.info(pid) else { return nil }
        let parent = info.kp_eproc.e_ppid
        return parent > 0 ? parent : nil
    }

    public func tty(of pid: Int32) -> String? {
        guard let info = Self.info(pid) else { return nil }
        let device = info.kp_eproc.e_tdev
        guard device != -1, let name = devname(device, S_IFCHR) else { return nil }
        let path = "/dev/" + String(cString: name)
        return Validate.isTTYPath(path) ? path : nil
    }

    private static func info(_ pid: Int32) -> kinfo_proc? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        guard sysctl(&mib, 4, &info, &size, nil, 0) == 0, size > 0 else { return nil }
        return info
    }
}

extension ProcessTree {
    /// `pid`, its parent, grandparent… up to launchd (bounded).
    public func ancestors(of pid: Int32, limit: Int = 32) -> [Int32] {
        var chain = [pid]
        var current = pid
        while chain.count < limit, let parent = parent(of: current), parent > 1, !chain.contains(parent) {
            chain.append(parent)
            current = parent
        }
        return chain
    }
}
