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
