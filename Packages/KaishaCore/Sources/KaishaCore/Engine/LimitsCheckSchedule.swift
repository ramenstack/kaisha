import Foundation

/// What the Time Card and Diagnostics show about plan-limit checks (ADR-0007).
public struct LimitsCheckStatus: Sendable, Equatable {
    /// Settings → Time card → "Check plan limits with a small Claude request".
    public var enabled = false
    public var running = false
    /// Why the last check failed; nil after a success.
    public var lastError: String?
    public var lastAttempt: Date?

    public init(enabled: Bool = false, running: Bool = false, lastError: String? = nil, lastAttempt: Date? = nil) {
        self.enabled = enabled
        self.running = running
        self.lastError = lastError
        self.lastAttempt = lastAttempt
    }
}

/// When Kaisha runs a plan-limit check (`PlanLimitsChecker`): each one is a real Claude request that
/// counts toward the plan, so as rarely as keeps the Time Card useful.
/// - Never while checks are off or one is running.
/// - Never while a reading (from either source) is fresher than 15 minutes, or 5 when you open the menu.
///   A terminal session's status line keeps the card fresh for free, so checks then don't run at all.
/// - On their own, only while a session is working or was in the last hour; opening the menu asks for one.
/// - At most every 15 minutes (5 when asked); after failures, 15 min, 30, 1 h, 2 h, then every 4 h.
public struct LimitsCheckSchedule: Sendable, Equatable {
    public static let interval: TimeInterval = 15 * 60
    public static let requestedInterval: TimeInterval = 5 * 60
    /// A session idle longer than this doesn't keep checks going.
    public static let activeWindow: TimeInterval = 60 * 60
    public static let maxBackoff: TimeInterval = 4 * 60 * 60

    public private(set) var status = LimitsCheckStatus()
    public private(set) var failures = 0

    public init(enabled: Bool = false) { status.enabled = enabled }

    public mutating func setEnabled(_ enabled: Bool) {
        guard enabled != status.enabled else { return }
        status.enabled = enabled
        // A fresh start: turning checks back on shouldn't wait out an old back-off.
        failures = 0
        status.lastError = nil
        status.lastAttempt = nil
    }

    /// `latest`: the freshest reading for the root. `sessionActive`: some session is working or was in
    /// the last hour. `requested`: you opened the menu (or just turned checks on).
    public func shouldCheck(now: Date, latest: PlanLimits?, sessionActive: Bool, requested: Bool) -> Bool {
        guard status.enabled, !status.running else { return false }
        let freshFor = requested ? Self.requestedInterval : Self.interval
        if let latest, now.timeIntervalSince(latest.capturedAt) < freshFor { return false }
        if let last = status.lastAttempt, now.timeIntervalSince(last) < gap(requested: requested) { return false }
        return requested || sessionActive
    }

    /// The wait after the last attempt: the normal interval, or the back-off after failures.
    func gap(requested: Bool) -> TimeInterval {
        guard failures > 0 else { return requested ? Self.requestedInterval : Self.interval }
        return min(Self.maxBackoff, Self.interval * pow(2, Double(failures - 1)))
    }

    public mutating func begin(now: Date) {
        status.running = true
        status.lastAttempt = now
    }

    public mutating func finish(error: String?) {
        status.running = false
        status.lastError = error
        failures = error == nil ? 0 : failures + 1
    }
}
