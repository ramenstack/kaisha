import Foundation

/// The office's two sounds (synthesized by `scripts/sounds/synthesize.py`; off by default).
public enum SoundCue: String, Sendable, CaseIterable {
    /// A session newly needs you.
    case chime
    /// A permission request was answered (the stamp lands).
    case hanko
}

/// Decides which sounds a snapshot change should play. Each cue plays at most once per
/// `minInterval`, so a burst of sessions changing together makes one sound, not a clatter.
public struct OfficeSounds: Sendable {
    public static let minInterval: TimeInterval = 1.5

    private var previous: [String: Activity]?
    private var lastPlayed: [SoundCue: Date] = [:]

    public init() {}

    public mutating func cues(for sessions: [SessionState], at now: Date) -> [SoundCue] {
        let current = Dictionary(
            sessions.map { ($0.id, $0.activity) }, uniquingKeysWith: { first, _ in first })
        defer { previous = current }
        // What's already happening at launch isn't news.
        guard let previous else { return [] }

        var wanted = Set<SoundCue>()
        for (id, activity) in current {
            let before = previous[id]
            if activity.needsYou, !(before?.needsYou ?? false) { wanted.insert(.chime) }
            if case .needsPermission = before, !activity.needsYou, activity != .leaving {
                wanted.insert(.hanko)
            }
        }
        return SoundCue.allCases.filter { cue in
            guard wanted.contains(cue) else { return false }
            if let last = lastPlayed[cue], now.timeIntervalSince(last) < Self.minInterval { return false }
            lastPlayed[cue] = now
            return true
        }
    }
}
