import Foundation

/// Polls `claude agents --json` per Claude root (PRD FR-2).
///
/// Each call costs ~0.1 s CPU, so the base interval is 10 s; `trigger()` requests an
/// early, debounced poll (e.g. when the registry changes) and `setFastMode(true)` drops
/// the interval to 2 s while any session needs the user, so approvals clear quickly.
public actor AgentsPoller {
    public enum Event: Sendable, Equatable {
        case snapshot(AgentsSnapshot)
        case unavailable(rootId: String, reason: String)
    }

    private let roots: [ClaudeRoot]
    private let runner: any ProcessRunning
    private let executable: URL?
    private let baseEnvironment: [String: String]
    private let standardRoot: URL
    private let normalInterval: Duration
    private let fastInterval: Duration
    private let debounce: Duration
    private var fastMode = false
    /// Enhanced Mode healthy (hooks flowing): poll every 30 s instead of 10 s (FR-2).
    private var relaxed = false
    private let relaxedInterval: Duration = .seconds(30)
    private var continuation: AsyncStream<Event>.Continuation?
    private var loopTask: Task<Void, Never>?
    private var wakeTask: Task<Void, Never>?
    private var lastPoll: ContinuousClock.Instant?

    public init(
        roots: [ClaudeRoot],
        executable: URL?,
        runner: any ProcessRunning = ProcessRunner(),
        environment: [String: String] = ProcessInfo.processInfo.environment,
        homeDirectory: URL = FileManager.default.homeDirectoryForCurrentUser,
        normalInterval: Duration = .seconds(10),
        fastInterval: Duration = .seconds(2),
        debounce: Duration = .milliseconds(300)
    ) {
        self.roots = roots
        self.executable = executable
        self.runner = runner
        self.baseEnvironment = environment
        self.standardRoot = homeDirectory.appending(path: ".claude", directoryHint: .isDirectory).standardizedFileURL
        self.normalInterval = normalInterval
        self.fastInterval = fastInterval
        self.debounce = debounce
    }

    /// Starts polling and returns the event stream. Call once.
    public func events() -> AsyncStream<Event> {
        let (stream, continuation) = AsyncStream.makeStream(of: Event.self, bufferingPolicy: .bufferingNewest(8))
        self.continuation = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.stop() }
        }
        loopTask = Task { [weak self] in
            await self?.runLoop()
        }
        return stream
    }

    public func stop() {
        loopTask?.cancel()
        wakeTask?.cancel()
        loopTask = nil
        wakeTask = nil
        continuation?.finish()
        continuation = nil
    }

    /// Requests a poll soon (debounced), e.g. after a registry change.
    public func trigger() {
        guard wakeTask == nil else { return }
        let delay = debounce
        wakeTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            await self?.pollFromTrigger()
        }
    }

    /// A manual refresh (the Time Card's button): a poll soon, unless one ran within the normal interval,
    /// so pressing it repeatedly never polls faster than the loop does.
    public func refresh() {
        if let lastPoll, ContinuousClock.now - lastPoll < normalInterval { return }
        trigger()
    }

    public func setRelaxed(_ enabled: Bool) {
        relaxed = enabled
    }

    public func setFastMode(_ enabled: Bool) {
        fastMode = enabled
    }

    private func pollFromTrigger() async {
        wakeTask = nil
        await pollAll()
    }

    private func runLoop() async {
        while !Task.isCancelled {
            let interval = fastMode ? fastInterval : relaxed ? relaxedInterval : normalInterval
            if let lastPoll, ContinuousClock.now - lastPoll < interval {
                try? await Task.sleep(for: interval - (ContinuousClock.now - lastPoll))
                continue
            }
            await pollAll()
        }
    }

    private func pollAll() async {
        lastPoll = .now
        for root in roots {
            continuation?.yield(await poll(root))
        }
    }

    private func poll(_ root: ClaudeRoot) async -> Event {
        guard let executable else {
            return .unavailable(rootId: root.id, reason: "claude CLI not found")
        }
        let environment = Self.environment(for: root, base: baseEnvironment, standardRoot: standardRoot)
        do {
            let result = try await runner.run(
                executable: executable,
                arguments: ["agents", "--json"],
                environment: environment,
                currentDirectory: nil,
                timeout: .seconds(5)
            )
            guard !result.timedOut else { return .unavailable(rootId: root.id, reason: "timed out") }
            guard result.exitCode == 0 else {
                return .unavailable(rootId: root.id, reason: "exit code \(result.exitCode)")
            }
            guard let snapshot = AgentsSnapshot.parse(result.stdout, rootId: root.id, capturedAt: .now) else {
                return .unavailable(rootId: root.id, reason: "unexpected output")
            }
            return .snapshot(snapshot)
        } catch {
            return .unavailable(rootId: root.id, reason: "launch failed")
        }
    }

    /// Environment for `claude agents` against `root`. Any root other than the standard `~/.claude`
    /// (including test overrides) gets `CLAUDE_CONFIG_DIR`, so the CLI never reads the wrong root.
    /// The standard root runs without it, because setting it also moves where Claude Code looks
    /// for its global config.
    static func environment(for root: ClaudeRoot, base: [String: String], standardRoot: URL) -> [String: String] {
        var environment = base
        if root.path.standardizedFileURL.path == standardRoot.standardizedFileURL.path {
            environment.removeValue(forKey: "CLAUDE_CONFIG_DIR")
        } else {
            environment["CLAUDE_CONFIG_DIR"] = root.path.path
        }
        return environment
    }
}
