import Foundation

/// How long a session's prompt cache stays warm (FR-34). Every request that reads or writes the
/// cache refreshes it for the TTL of its newest write: 1 hour or 5 minutes. A reply sent after it
/// expires pays to cache the whole context again, at more than the input price.
public struct PromptCache: Sendable, Equatable {
    public static let fiveMinutes: TimeInterval = 5 * 60
    public static let oneHour: TimeInterval = 60 * 60

    /// When the newest request that used the cache was sent.
    public var refreshedAt: Date
    public var ttl: TimeInterval

    public init(refreshedAt: Date, ttl: TimeInterval) {
        self.refreshedAt = refreshedAt
        self.ttl = ttl
    }

    public var expiresAt: Date { refreshedAt.addingTimeInterval(ttl) }

    public func remaining(now: Date) -> TimeInterval { max(0, expiresAt.timeIntervalSince(now)) }

    public func isWarm(now: Date) -> Bool { now < expiresAt }

    /// The TTL a response's cache writes set: 5 minutes if any write is a 5-minute one (cautious:
    /// that part goes cold first), 1 hour if all are, nil when it wrote nothing. Writes without
    /// a TTL breakdown are 5-minute writes (`TokenCounts`).
    static func ttl(of tokens: TokenCounts) -> TimeInterval? {
        if tokens.cacheWrite5m > 0 { return fiveMinutes }
        if tokens.cacheWrite1h > 0 { return oneHour }
        return nil
    }
}
