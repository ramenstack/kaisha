import Darwin
import Foundation

/// Decides whether a registry entry's process is still the Claude Code process that wrote it.
public protocol ProcessLivenessChecking: Sendable {
    func isAlive(pid: Int32, procStart: String?) -> Bool
}

/// `kill(pid, 0)` plus a process-start-time match, which guards against PID reuse.
public struct DarwinProcessLiveness: ProcessLivenessChecking {
    /// Allowed skew between the registry's `procStart` (1 s resolution) and the kernel's start time.
    public let tolerance: TimeInterval

    public init(tolerance: TimeInterval = 2) {
        self.tolerance = tolerance
    }

    public func isAlive(pid: Int32, procStart: String?) -> Bool {
        guard pid > 0 else { return false }
        if kill(pid, 0) != 0 && errno != EPERM { return false }
        guard let procStart,
            let expected = ProcStart.parse(procStart),
            let actual = Self.startTime(of: pid)
        else {
            return true  // alive, but can't verify identity — prefer showing the session
        }
        return abs(actual.timeIntervalSince(expected)) <= tolerance
    }

    /// Kernel start time of `pid` via `sysctl(KERN_PROC_PID)`.
    public static func startTime(of pid: Int32) -> Date? {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var mib: [Int32] = [CTL_KERN, KERN_PROC, KERN_PROC_PID, pid]
        let result = mib.withUnsafeMutableBufferPointer { buffer in
            sysctl(buffer.baseAddress, u_int(buffer.count), &info, &size, nil, 0)
        }
        guard result == 0, size > 0 else { return nil }
        let start = info.kp_proc.p_un.__p_starttime
        guard start.tv_sec > 0 else { return nil }
        return Date(timeIntervalSince1970: TimeInterval(start.tv_sec) + TimeInterval(start.tv_usec) / 1_000_000)
    }
}

/// Parses the registry's `procStart` (`ps -o lstart` format, UTC), e.g. `"Mon Nov 16 19:39:07 2026"`.
public enum ProcStart {
    private static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]

    public static func parse(_ value: String) -> Date? {
        let parts = value.split(whereSeparator: \.isWhitespace)
        guard parts.count == 5,
            let monthIndex = months.firstIndex(of: String(parts[1])),
            let day = Int(parts[2]),
            let year = Int(parts[4])
        else { return nil }
        let time = parts[3].split(separator: ":").compactMap { Int($0) }
        guard time.count == 3 else { return nil }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        let components = DateComponents(
            year: year, month: monthIndex + 1, day: day, hour: time[0], minute: time[1], second: time[2])
        return calendar.date(from: components)
    }
}
