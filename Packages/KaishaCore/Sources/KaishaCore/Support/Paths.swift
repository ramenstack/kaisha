import Foundation

/// Resolves every filesystem location Kaisha uses.
///
/// Test/dev isolation (CLAUDE.md "Security boundaries"):
/// - `KAISHA_HOME` replaces both `~/.kaisha` and the Application Support folder.
/// - `KAISHA_CLAUDE_ROOT` replaces the Claude Code roots entirely, so tests never touch the real `~/.claude`.
public struct Paths: Sendable, Equatable {
    /// `~/.kaisha` — integration surface referenced from Claude Code settings (`bin/`, `run/`).
    public let kaishaHome: URL
    /// `~/Library/Application Support/Kaisha` — app state (desks, config, backups, ledgers).
    public let appSupport: URL
    /// Claude Code roots to observe, default root first.
    public let claudeRoots: [ClaudeRoot]
    public let homeDirectory: URL

    public init(kaishaHome: URL, appSupport: URL, claudeRoots: [ClaudeRoot], homeDirectory: URL) {
        self.kaishaHome = kaishaHome
        self.appSupport = appSupport
        self.claudeRoots = claudeRoots
        self.homeDirectory = homeDirectory
    }

    public static func resolve(
        environment: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser
    ) -> Paths {
        let home = homeDirectory.standardizedFileURL

        let kaishaHome: URL
        let appSupport: URL
        if let override = environment["KAISHA_HOME"].flatMap(nonEmpty) {
            kaishaHome = expand(override, home: home)
            appSupport = kaishaHome.appending(path: "AppSupport", directoryHint: .isDirectory)
        } else {
            kaishaHome = home.appending(path: ".kaisha", directoryHint: .isDirectory)
            appSupport = home.appending(path: "Library/Application Support/Kaisha", directoryHint: .isDirectory)
        }

        var roots: [ClaudeRoot] = []
        if let override = environment["KAISHA_CLAUDE_ROOT"].flatMap(nonEmpty) {
            roots = [ClaudeRoot.make(path: expand(override, home: home), isDefault: true)]
        } else {
            let defaultRoot = ClaudeRoot.make(
                path: home.appending(path: ".claude", directoryHint: .isDirectory), isDefault: true)
            roots = [defaultRoot]
            if let configDir = environment["CLAUDE_CONFIG_DIR"].flatMap(nonEmpty) {
                let extra = ClaudeRoot.make(path: expand(configDir, home: home), isDefault: false)
                if extra.path != defaultRoot.path { roots.append(extra) }
            }
        }

        return Paths(kaishaHome: kaishaHome, appSupport: appSupport, claudeRoots: roots, homeDirectory: home)
    }

    /// Replaces a leading home-directory prefix with `~` for display.
    public func abbreviate(_ path: String) -> String {
        let homePath = homeDirectory.path
        if path == homePath { return "~" }
        if path.hasPrefix(homePath + "/") { return "~" + path.dropFirst(homePath.count) }
        return path
    }

    private static func nonEmpty(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func expand(_ path: String, home: URL) -> URL {
        if path == "~" { return home }
        if path.hasPrefix("~/") { return home.appending(path: String(path.dropFirst(2))).standardizedFileURL }
        return URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
    }
}
