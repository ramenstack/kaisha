import Foundation

/// Reads plan limits with one small headless Claude Code request (ADR-0007, FR-14), for people
/// whose sessions don't run the status line (the desktop app never does).
///
/// The request is `claude -p` on Haiku in safe mode (no CLAUDE.md, skills, plugins, hooks or MCP), with a
/// one-line system prompt, no tools and nothing saved, so it costs about 1,000 tokens, carries nothing
/// of yours, and never shows up as a session. Its `rate_limit_event` carries the 5-hour and weekly
/// windows. The reply itself is never kept or logged.
/// Runs only when Settings → Time card → "Check plan limits" is on; `LimitsCheckSchedule` says when.
public actor PlanLimitsChecker {
    public enum Outcome: Sendable, Equatable {
        case limits(PlanLimits)
        /// A short reason for Settings and the Time Card; never Claude Code's own output.
        case failed(String)
    }

    /// The whole request, as an argv array (no shell).
    public static let arguments: [String] = [
        "-p", "OK",
        "--model", "haiku",
        "--output-format", "stream-json", "--verbose",
        "--max-turns", "1",
        "--tools", "",
        "--system-prompt", "Reply with OK.",
        "--safe-mode",
        "--strict-mcp-config",
        "--no-session-persistence",
        "--settings", #"{"disableAllHooks":true}"#,
    ]
    public static let timeout: Duration = .seconds(60)

    private let executable: URL?
    private let unavailableReason: String
    private let runner: any ProcessRunning
    private let environment: [String: String]
    public nonisolated let rootId: String
    /// The request's working folder (`<appSupport>/limits-check`), so its sessions are easy to ignore.
    public nonisolated let workDirectory: URL
    /// `workDirectory` as written and with symlinks resolved (`/tmp` is `/private/tmp`): a session's
    /// `cwd` is either.
    public nonisolated let workDirectoryPaths: Set<String>

    /// `executable` nil = checks can't run (`unavailableReason` says why).
    public init(
        executable: URL?, unavailableReason: String = "Claude Code wasn't found", root: ClaudeRoot,
        runner: any ProcessRunning = ProcessRunner(), environment: [String: String], homeDirectory: URL,
        workDirectory: URL
    ) {
        self.executable = executable
        self.unavailableReason = unavailableReason
        self.runner = runner
        self.rootId = root.id
        self.workDirectory = workDirectory
        self.workDirectoryPaths = [
            workDirectory.standardizedFileURL.path, workDirectory.resolvingSymlinksInPath().standardizedFileURL.path,
        ]
        let standardRoot = homeDirectory.appending(path: ".claude", directoryHint: .isDirectory)
        self.environment = Self.environment(
            AgentsPoller.environment(for: root, base: environment, standardRoot: standardRoot))
    }

    /// The subscription's limits come only with its own login: an API key in Kaisha's environment
    /// would bill the key instead and carry no plan windows, so it never reaches the request.
    static func environment(_ base: [String: String]) -> [String: String] {
        var environment = base
        for key in ["ANTHROPIC_API_KEY", "ANTHROPIC_AUTH_TOKEN", "KAISHA_LIMITS_CHECK_BIN"] {
            environment.removeValue(forKey: key)
        }
        return environment
    }

    public func check(now: Date = Date()) async -> Outcome {
        guard let executable else { return .failed(unavailableReason) }
        try? FileManager.default.createDirectory(
            at: workDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // An older or pre-made folder gets the same private mode.
        try? FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: workDirectory.path)
        let result: ProcessResult
        do {
            result = try await runner.run(
                executable: executable, arguments: Self.arguments, environment: environment,
                currentDirectory: workDirectory, timeout: Self.timeout)
        } catch {
            return .failed("Claude Code couldn't start")
        }
        if let limits = RateLimitEvent.limits(streamJSON: result.stdout, rootId: rootId, capturedAt: now) {
            return .limits(limits)
        }
        if result.timedOut { return .failed("Claude Code didn't answer within a minute") }
        if Self.mentionsLogin(result.stdout) || Self.mentionsLogin(result.stderr) {
            return .failed("Claude Code isn't logged in")
        }
        if result.exitCode != 0 { return .failed("Claude Code stopped with an error (exit code \(result.exitCode))") }
        return .failed("The reply had no plan limits (only Pro, Max and Ultra plans have them)")
    }

    /// Only looks for the words; the output itself is dropped.
    private static func mentionsLogin(_ data: Data) -> Bool {
        let text = (String(bytes: data.prefix(64 * 1024), encoding: .utf8) ?? "").lowercased()
        return text.contains("/login") || text.contains("not logged in") || text.contains("invalid api key")
    }
}
