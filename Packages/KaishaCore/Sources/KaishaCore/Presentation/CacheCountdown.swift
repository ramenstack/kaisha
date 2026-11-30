import Foundation

/// The session card's prompt-cache line (FR-34): "Prompt cache: 52 min left", "… 42 s left" or
/// "… cold". Minutes count down like a timer: 52 min until 51 minutes are left.
public struct CacheCountdown: Sendable, Equatable {
    public enum Level: Sendable, Equatable { case warm, endingSoon, cold }

    public var level: Level
    public var text: String

    public static func make(_ cache: PromptCache, now: Date) -> CacheCountdown {
        let left = cache.expiresAt.timeIntervalSince(now)
        let seconds = wholeSeconds(left)
        guard seconds > 0 else { return CacheCountdown(level: .cold, text: "Prompt cache: cold") }
        let level: Level = left <= endingSoon(ttl: cache.ttl) ? .endingSoon : .warm
        let remaining = seconds >= 60 ? "\((seconds + 59) / 60) min left" : "\(seconds) s left"
        return CacheCountdown(level: level, text: "Prompt cache: " + remaining)
    }

    /// When the line next changes (its text or its level), or nil once the cache is cold. Drives
    /// the card's timeline: a tick a minute, then a tick a second in the last minute.
    public static func nextChange(after now: Date, cache: PromptCache) -> Date? {
        let left = cache.expiresAt.timeIntervalSince(now)
        let seconds = wholeSeconds(left)
        guard seconds > 0 else { return nil }
        var nextLeft = TimeInterval(seconds > 60 ? 60 * ((seconds - 1) / 60) : seconds - 1)
        let soon = endingSoon(ttl: cache.ttl)
        if left > soon { nextLeft = max(nextLeft, soon) }
        let next = cache.expiresAt.addingTimeInterval(-nextLeft)
        return next > now ? next : now.addingTimeInterval(1)
    }

    /// The last stretch is flagged: 5 minutes of a 1-hour cache, 1 minute of a 5-minute one.
    static func endingSoon(ttl: TimeInterval) -> TimeInterval { min(5 * 60, ttl / 5) }

    /// Seconds left, rounded up; the tolerance keeps a tick that lands exactly on a boundary
    /// (give or take floating-point error) on the boundary's lower side.
    private static func wholeSeconds(_ left: TimeInterval) -> Int {
        Int((left - 0.001).rounded(.up))
    }
}
