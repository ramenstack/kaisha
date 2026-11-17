import Foundation

/// First-run onboarding (Phase 1.1): what Kaisha reads, the Enhanced Mode offer, and which
/// permissions macOS may ask for — and when. Completion is stored under Kaisha's own
/// Application Support folder (so isolated `KAISHA_HOME` runs never touch the real state).
public enum Onboarding {
    /// Bump when the onboarding content changes enough to show it again.
    public static let version = 1

    /// One thing Kaisha reads, shown on the first page.
    public struct Source: Sendable, Equatable, Identifiable {
        public var id: String { title }
        public var title: String
        /// Where, `~`-abbreviated.
        public var location: String
        public var detail: String
    }

    /// One macOS permission, asked lazily.
    public struct Permission: Sendable, Equatable, Identifiable {
        public var id: String { title }
        public var title: String
        public var when: String
        public var symbol: String
    }

    public static func sources(paths: Paths) -> [Source] {
        let roots = paths.claudeRoots
        func locations(_ path: (ClaudeRoot) -> URL, suffix: String) -> String {
            roots.map { paths.abbreviate(path($0).path) + suffix }.joined(separator: ", ")
        }
        return [
            Source(
                title: "Session registry", location: locations(\.sessionsDirectory, suffix: "/*.json"),
                detail: "Which sessions are running, their names and folders."),
            Source(
                title: "Session status", location: "claude agents --json",
                detail:
                    "Busy, idle or waiting for you. Kaisha runs the claude CLI every 10 s (2 s while someone needs you)."
            ),
            Source(
                title: "Transcripts", location: locations(\.projectsDirectory, suffix: "/**/*.jsonl"),
                detail: "Token counts, model and git branch only. Never your prompts, code or tool output."),
            Source(
                title: "Pull requests (optional)", location: "gh pr list",
                detail: "The open PR for a session's branch, if the GitHub CLI is installed and signed in."),
        ]
    }

    public static let permissions: [Permission] = [
        Permission(
            title: "Automation (Terminal, iTerm2)",
            when: "The first time you click a session to bring its tab forward.",
            symbol: "macwindow.on.rectangle"),
        Permission(
            title: "Notifications", when: "Only if you turn on an alert in Settings → General.",
            symbol: "bell"),
        Permission(
            title: "Widget data",
            when: "macOS may ask once to let the Kaisha widget read the office snapshot.",
            symbol: "square.grid.2x2"),
    ]

    struct State: Codable {
        var version: Int
        var completedAt: Date
    }

    static func stateURL(appSupport: URL) -> URL {
        appSupport.appending(path: "onboarding.json", directoryHint: .notDirectory)
    }

    /// True on first run, or when the onboarding changed since it was last completed.
    public static func isNeeded(appSupport: URL) -> Bool {
        guard let data = try? Data(contentsOf: stateURL(appSupport: appSupport)) else { return true }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let state = try? decoder.decode(State.self, from: data) else { return true }
        return state.version < version
    }

    public static func markCompleted(appSupport: URL, now: Date = Date()) throws {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        try SecureFile.write(
            encoder.encode(State(version: version, completedAt: now)),
            to: stateURL(appSupport: appSupport))
    }
}
