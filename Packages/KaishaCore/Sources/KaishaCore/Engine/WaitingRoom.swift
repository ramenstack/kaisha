import Foundation

/// The waiting room (待合室, FR-32): sessions with no activity for a long time leave their desks, so
/// the office shows who's working. Any new activity brings a session back, to its old desk when it's
/// still free. Sessions that need you, are working, are rate limited or hit an error never wait.
public enum WaitingRoom {
    /// Quiet hours before a session moves to the waiting room, unless Settings say otherwise.
    public static let defaultHours = 12
    /// The range Settings offer.
    public static let hours = 1...72

    /// Whether `session` belongs in the waiting room at `now`. `threshold` nil means the waiting room is off.
    public static func isWaiting(_ session: SessionState, now: Date, after threshold: TimeInterval?) -> Bool {
        guard let threshold, let start = session.idleStartedAt else { return false }
        switch session.activity {
        case .idle, .napping, .waitingOnPR: return now.timeIntervalSince(start) >= threshold
        default: return false
        }
    }

    /// Hours in the waiting room before a session is removed from it, unless Settings say otherwise.
    public static let defaultRemoveHours = 48
    /// The range Settings offer for removal (up to a week).
    public static let removeHours = 1...168

    /// Whether `session` has been in the waiting room for `removeAfter` and is no longer shown
    /// anywhere (FR-32). It comes back as soon as it's active again. `removeAfter` nil keeps it.
    public static func isRemoved(
        _ session: SessionState, now: Date, after threshold: TimeInterval?, removeAfter: TimeInterval?
    ) -> Bool {
        guard let threshold, let removeAfter, isWaiting(session, now: now, after: threshold),
            let start = session.idleStartedAt
        else { return false }
        return now.timeIntervalSince(start) >= threshold + removeAfter
    }

    /// Removal time for a Settings value in hours: 0 or less keeps sessions in the waiting room.
    public static func removeThreshold(hours: Int) -> TimeInterval? {
        guard hours > 0 else { return nil }
        return TimeInterval(min(max(hours, removeHours.lowerBound), removeHours.upperBound)) * 3600
    }

    /// The quiet time for a Settings value in hours: 0 or less turns the waiting room off; anything
    /// else is clamped to `hours`.
    public static func threshold(hours: Int) -> TimeInterval? {
        guard hours > 0 else { return nil }
        return TimeInterval(min(max(hours, Self.hours.lowerBound), Self.hours.upperBound)) * 3600
    }

    /// Waiting sessions, longest-quiet first (ties by id, so the order is stable).
    static func ordered(_ sessions: [SessionState]) -> [SessionState] {
        sessions.sorted {
            ($0.idleStartedAt ?? .distantFuture, $0.id) < ($1.idleStartedAt ?? .distantFuture, $1.id)
        }
    }
}
