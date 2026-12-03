import Foundation

/// Decides when to notify about plan limits (FR-16): crossing 80% or 95% of the 5-hour or weekly
/// limit fires at most once per limit window (a window is identified by its reset time).
public struct LimitThresholds: Codable, Sendable, Equatable {
    public static let levels = [80, 95]

    public struct Crossing: Sendable, Equatable {
        public var window: String
        public var level: Int
        public var usedPercentage: Double
        public var resetsAt: Date?
    }

    /// Fired keys: `<root>|<window>|<reset epoch>|<level>`.
    public private(set) var fired: Set<String> = []

    public init() {}

    /// Returns the crossings to announce now (only the highest level per window) and records them.
    public mutating func evaluate(_ limits: PlanLimits, now: Date) -> [Crossing] {
        var crossings: [Crossing] = []
        for (window, limit) in [("5-hour", limits.fiveHour), ("weekly", limits.sevenDay)] {
            guard let limit, limit.resetsAt.map({ $0 > now }) ?? true else { continue }
            let reached = Self.levels.filter { Double($0) <= limit.usedPercentage }
            guard let highest = reached.max() else { continue }
            let base = "\(limits.rootId)|\(window)|\(Int(limit.resetsAt?.timeIntervalSince1970 ?? 0))"
            let newLevels = reached.filter { !fired.contains("\(base)|\($0)") }
            guard !newLevels.isEmpty else { continue }
            reached.forEach { fired.insert("\(base)|\($0)") }
            if newLevels.contains(highest) {
                crossings.append(
                    Crossing(
                        window: window, level: highest, usedPercentage: limit.usedPercentage, resetsAt: limit.resetsAt))
            }
        }
        prune(now: now)
        return crossings
    }

    /// Windows that reset more than a day ago can't fire again.
    private mutating func prune(now: Date) {
        fired = fired.filter { key in
            let parts = key.split(separator: "|")
            guard parts.count == 4, let epoch = TimeInterval(parts[2]), epoch > 0 else { return true }
            return Date(timeIntervalSince1970: epoch) > now.addingTimeInterval(-24 * 3600)
        }
    }

    /// "You've used 83% of your 5-hour limit. It resets at 19:40, in 2h 14m."
    public func notificationBody(
        for crossing: Crossing, now: Date, calendar: Calendar = .current, locale: Locale = .current
    ) -> String {
        let reset = crossing.resetsAt.map {
            let reset = TimeCard.reset(at: $0, now: now, calendar: calendar, locale: locale)
            return " It resets at \(reset.when), in \(reset.within)."
        }
        return "You've used \(Int(crossing.usedPercentage.rounded()))% of your \(crossing.window) limit."
            + (reset ?? "")
    }
}
