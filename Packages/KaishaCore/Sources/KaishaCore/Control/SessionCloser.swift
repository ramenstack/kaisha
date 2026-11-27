import Foundation

/// Close Session (PRD FR-31, ADR-0005): stops a **background** session with the documented
/// `claude stop <id>`, which keeps its conversation (`claude attach <id>` reopens it).
///
/// The only way Kaisha changes a session, and only after the user confirms. Interactive sessions
/// (Terminal, Desktop app, IDE) are never signalled; they close where they run.
public struct SessionCloser: Sendable {
    public enum Outcome: Sendable, Equatable {
        case stopped
        /// Not a background session, or no valid short id: nothing ran.
        case notClosable
        case failed(String)
    }

    /// Exactly what will run; the confirmation shows `displayString` before anything happens.
    public struct Command: Sendable, Equatable {
        public let agentId: String
        public let rootId: String

        public var arguments: [String] { ["stop", agentId] }
        public var displayString: String { "claude stop \(agentId)" }
        public var reopenHint: String { "claude attach \(agentId)" }
    }

    /// Background states `claude stop` can't act on (the session has already exited).
    static let finishedStates: Set<String> = ["done", "failed", "stopped"]

    /// The command for `session`, or `nil` when Kaisha must not close it: interactive sessions,
    /// sessions no longer listed by `claude agents` (no short id), finished or leaving ones.
    public static func command(for session: SessionState) -> Command? {
        guard session.isBackground, !session.isLeaving, let id = session.agentId, Validate.isAgentId(id),
            !finishedStates.contains(session.agentState ?? "")
        else { return nil }
        return Command(agentId: id, rootId: session.rootId)
    }

    let executable: URL?
    let runner: any ProcessRunning
    let environment: [String: String]
    let roots: [ClaudeRoot]
    let standardRoot: URL
    let timeout: Duration

    public init(
        executable: URL?,
        runner: any ProcessRunning = ProcessRunner(),
        environment: [String: String],
        roots: [ClaudeRoot],
        homeDirectory: URL,
        timeout: Duration = .seconds(15)
    ) {
        self.executable = executable
        self.runner = runner
        self.environment = environment
        self.roots = roots
        self.standardRoot = homeDirectory.appending(path: ".claude", directoryHint: .isDirectory).standardizedFileURL
        self.timeout = timeout
    }

    /// Runs `claude stop <id>` against the session's own Claude root (argv only, no shell).
    public func run(_ command: Command) async -> Outcome {
        guard Validate.isAgentId(command.agentId) else { return .notClosable }
        guard let executable else { return .failed("the claude command wasn't found") }
        guard let root = roots.first(where: { $0.id == command.rootId }) else {
            return .failed("its Claude folder isn't watched any more")
        }
        let environment = AgentsPoller.environment(for: root, base: environment, standardRoot: standardRoot)
        let result: ProcessResult
        do {
            result = try await runner.run(
                executable: executable, arguments: command.arguments, environment: environment,
                currentDirectory: nil, timeout: timeout)
        } catch {
            return .failed("the claude command couldn't start")
        }
        if result.timedOut { return .failed(Self.timedOutReason) }
        guard result.exitCode == 0 else {
            return .failed(Self.reason(stderr: result.stderr) ?? "claude stop exited with code \(result.exitCode)")
        }
        return .stopped
    }

    static let timedOutReason =
        "claude stop didn't answer in time; the session may still be stopping (check claude agents)"

    /// First line of the CLI's error output, for the alert only (never logged or stored):
    /// no terminal colour codes, printable characters, at most 160 of them.
    static func reason(stderr: Data) -> String? {
        guard let raw = String(bytes: stderr.prefix(4096), encoding: .utf8) else { return nil }
        let text =
            raw
            .replacing(#/\x1B\][^\x07\x1B]*(?:\x07|\x1B\\)/#, with: "")  // OSC, e.g. hyperlinks
            .replacing(#/\x1B\[[0-9;?]*[ -\/]*[@-~]/#, with: "")  // CSI, e.g. colours
        guard
            let line = text.split(whereSeparator: \.isNewline).lazy
                .map({ $0.trimmingCharacters(in: .whitespaces) }).first(where: { !$0.isEmpty })
        else { return nil }
        let printable = String(
            String.UnicodeScalarView(
                line.unicodeScalars.filter {
                    !$0.properties.isDefaultIgnorableCodePoint && $0.value >= 0x20 && !(0x7F...0x9F).contains($0.value)
                }))
        return printable.isEmpty ? nil : Validate.clamp(printable, maxLength: 160)
    }
}
