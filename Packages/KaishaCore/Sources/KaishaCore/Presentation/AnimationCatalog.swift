import Foundation

/// One salaryman animation from the art spec (`docs/art/prompt-guide.md` §3.5): which frames,
/// how fast, whether it loops, where in the office it plays and what the UI overlays on top.
public struct AnimationClip: Sendable, Equatable {
    /// Where the character stands for this activity (PRD §9.5).
    public enum Place: Sendable, Equatable, CaseIterable {
        case desk, bucho, copier, filing, shredder, timeClock, elevator
    }

    /// UI overlay drawn above the head (bubbles and badges are separate sprites).
    public enum Overlay: Sendable, Equatable {
        case alert, question, thinking, sleeping, sweat, clock, unknown
        case pullRequest(PRStatus.CI, needsAttention: Bool)
        case helpers(Int)
    }

    public enum Facing: String, Sendable, Equatable {
        case southWest = "sw"
        case northEast = "ne"
    }

    /// Spec animation name as used in file names (`typing`, `copier`, …).
    public var name: String
    public var facing: Facing
    public var frameCount: Int
    public var fps: Double
    public var loops: Bool
    public var place: Place
    public var overlay: Overlay?

    /// `salaryman_<name>_<dir>_01…NN` — the names `scripts/check-sprites.sh` and the atlas use.
    public var frameNames: [String] {
        (1...max(1, frameCount)).map { "salaryman_\(name)_\(facing.rawValue)_\(String(format: "%02d", $0))" }
    }
}

/// Activity → clip (PRD §9.5). Final art drops into the `Characters` atlas under these names
/// with no code changes; until then the placeholder figure plays the same clip.
public enum AnimationCatalog {
    public static let fps: Double = 10

    public static func clip(for activity: Activity) -> AnimationClip {
        switch activity {
        // The elevator is in the back corner: sessions walk in toward the viewer and out away from it.
        case .arriving: clip("walk", 6, place: .elevator)
        case .leaving: clip("walk", 6, .northEast, place: .elevator)
        case .thinking: clip("thinking", 4, overlay: .thinking)
        case .coding: clip("typing", 4)
        case .running: clip("copier", 4, .northEast, place: .copier)
        case .reading: clip("filing", 4, .northEast, place: .filing)
        case .delegating(let count): clip("typing", 4, overlay: count > 1 ? .helpers(count) : nil)
        case .needsPermission: clip("hankorequest", 2, place: .bucho, overlay: .alert)
        case .needsAnswer: clip("raisehand", 2, overlay: .question)
        case .waitingOnPR(let pr): clip("waitpr", 2, overlay: .pullRequest(pr.ci, needsAttention: pr.needsAttention))
        case .idle: clip("siptea", 6)
        case .napping: clip("nap", 4, overlay: .sleeping)
        case .done: clip("bow", 6, loops: false)
        case .error: clip("sweat", 4, overlay: .sweat)
        case .compacting: clip("shred", 4, .northEast, place: .shredder)
        case .rateLimited: clip("stareclock", 2, .northEast, place: .timeClock, overlay: .clock)
        case .unknown: clip("sitidle", 2, overlay: .unknown)
        }
    }

    /// The clip for a session that waits at its desk because its place is full (more sessions than
    /// spots at the copier, the bucho's desk, …): seated, keeping the activity's overlay. Desk and
    /// elevator activities are unchanged.
    public static func seatedClip(for activity: Activity) -> AnimationClip {
        let standing = clip(for: activity)
        guard standing.place != .desk, standing.place != .elevator else { return standing }
        let seated: AnimationClip =
            switch activity {
            case .needsPermission: clip("raisehand", 2)
            case .rateLimited: clip("sitidle", 2)
            default: clip("typing", 4)
            }
        return AnimationClip(
            name: seated.name, facing: seated.facing, frameCount: seated.frameCount, fps: seated.fps,
            loops: seated.loops, place: .desk, overlay: standing.overlay)
    }

    /// Every distinct clip the art needs (for sprite validation and preloading).
    public static var allClips: [AnimationClip] {
        let pr = PRStatus(number: 1, url: nil, title: "", ci: .none, review: .none, checkedAt: .distantPast)
        let activities: [Activity] = [
            .arriving, .leaving, .thinking, .coding(target: nil), .running(target: nil), .reading(target: nil),
            .needsPermission(tool: nil), .needsAnswer, .waitingOnPR(pr), .idle, .napping, .done, .error(nil),
            .compacting, .rateLimited(resetsAt: nil), .unknown,
        ]
        var seen = Set<String>()
        return activities.map(clip(for:)).filter { seen.insert("\($0.name)_\($0.facing.rawValue)").inserted }
    }

    private static func clip(
        _ name: String, _ frames: Int, _ facing: AnimationClip.Facing = .southWest, loops: Bool = true,
        place: AnimationClip.Place = .desk, overlay: AnimationClip.Overlay? = nil
    ) -> AnimationClip {
        AnimationClip(
            name: name, facing: facing, frameCount: frames, fps: fps, loops: loops, place: place, overlay: overlay)
    }
}
