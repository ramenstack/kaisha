import Foundation
import Testing

@testable import KaishaCore

/// A fake `claude` on disk: logs argv and `CLAUDE_CONFIG_DIR`, answers `agents --json` from a file
/// the test controls, and lets `stop` succeed, fail or hang. Never the real CLI.
struct FakeClaude {
    let temp: ShortTempDirectory
    var bin: URL { temp.url.appending(path: "bin") }
    var executable: URL { bin.appending(path: "claude") }
    var log: URL { temp.url.appending(path: "claude.log") }
    var agents: URL { temp.url.appending(path: "agents.json") }

    enum Stop { case succeed, fail(stderr: String, code: Int), hang }

    init(stop: Stop = .succeed, agents json: String = "[]") throws {
        temp = try ShortTempDirectory()
        try FileManager.default.createDirectory(at: temp.url.appending(path: "bin"), withIntermediateDirectories: true)
        try Data(json.utf8).write(to: temp.url.appending(path: "agents.json"))
        let onStop: String =
            switch stop {
            case .succeed: "exit 0"
            case .fail(let stderr, let code): "printf '%b' '\(stderr)' >&2; exit \(code)"
            case .hang: "/bin/sleep 5; exit 0"
            }
        let script = """
            #!/bin/sh
            case "$1" in
              agents) /bin/cat "\(temp.url.path)/agents.json" ;;
              stop) echo "$* | ${CLAUDE_CONFIG_DIR:-<standard>}" >> "\(temp.url.path)/claude.log"; \(onStop) ;;
              *) echo "unexpected $*" >> "\(temp.url.path)/claude.log"; exit 2 ;;
            esac
            """
        try Data(script.utf8).write(to: temp.url.appending(path: "bin/claude"))
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: temp.url.appending(path: "bin/claude").path)
    }

    func setAgents(_ json: String) throws { try Data(json.utf8).write(to: agents) }

    func calls() -> [String] {
        ((try? String(contentsOf: log, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
    }
}

private func session(
    kind: String?, agentId: String?, rootId: String = ClaudeRoot.defaultId,
    entrypoint: Entrypoint = .other("background"), agentState: String? = "blocked", activity: Activity = .needsAnswer
) -> SessionState {
    var state = SessionState(
        id: "0c7d13a6-8762-4bcb-94c8-43a685f49d2d", rootId: rootId, name: "Budget", cwd: "/tmp/p",
        entrypoint: entrypoint, activity: activity, now: .t0)
    state.kind = kind
    state.agentId = agentId
    state.agentState = agentState
    return state
}

@Suite("Close Session — which sessions and which command")
struct SessionCloserCommandTests {
    @Test(
        "agent ids: letters, digits, - and _, never a leading - or anything a shell would read",
        arguments: [
            ("0c7d13a6", true), ("00000000-0000-4000-8000-000000000014", true), ("a", true), ("bg_1", true),
            (String(repeating: "a", count: 64), true), ("", false), ("-rf", false), ("--all", false),
            ("_x", false), ("a b", false), ("a;b", false), ("$(x)", false), ("../x", false), ("a\n", false),
            ("é1", false), (String(repeating: "a", count: 65), false),
        ])
    func agentIds(value: String, valid: Bool) {
        #expect(Validate.isAgentId(value) == valid)
    }

    @Test("a background session with a valid short id gets exactly `claude stop <id>`")
    func backgroundCommand() throws {
        let command = try #require(SessionCloser.command(for: session(kind: "background", agentId: "0c7d13a6")))
        #expect(command.arguments == ["stop", "0c7d13a6"])
        #expect(command.displayString == "claude stop 0c7d13a6")
        #expect(command.reopenHint == "claude attach 0c7d13a6")
        #expect(command.rootId == ClaudeRoot.defaultId)
    }

    @Test(
        "interactive sessions, or background ones without a usable id, can't be closed",
        arguments: [
            ("interactive", "0c7d13a6"), (nil, "0c7d13a6"), ("background", nil), ("background", "-x"),
            ("background", "a b"),
        ] as [(String?, String?)])
    func notClosable(kind: String?, agentId: String?) {
        #expect(SessionCloser.command(for: session(kind: kind, agentId: agentId, entrypoint: .cli)) == nil)
    }

    @Test("the reducer keeps the short id from `claude agents` and labels the host Background")
    func reducerKeepsAgentId() throws {
        var reducer = StateReducer()
        let snapshot = try #require(
            AgentsSnapshot.parse(try Fixture.data("agents/agents-live.json"), rootId: "default", capturedAt: .t0))
        reducer.applyAgents(snapshot, now: .t0)
        let background = try #require(reducer.sessions.values.first { $0.isBackground })
        #expect(background.agentId == "00000000-0000-4000-8000-000000000014")
        #expect(background.hostLabel == "Background")
        #expect(SessionCloser.command(for: background) != nil)
        let interactive = reducer.sessions.values.filter { !$0.isBackground }
        #expect(!interactive.isEmpty)
        #expect(interactive.allSatisfy { SessionCloser.command(for: $0) == nil })
    }

    @Test(
        "finished or leaving background sessions aren't offered Close (stop can't act on them)",
        arguments: [("done", Activity.idle), ("failed", .error(nil)), ("stopped", .idle), ("working", .leaving)])
    func finishedOrLeaving(state: String, activity: Activity) {
        #expect(
            SessionCloser.command(
                for: session(kind: "background", agentId: "0c7d13a6", agentState: state, activity: activity)) == nil)
        let working = session(kind: "background", agentId: "0c7d13a6", agentState: "working")
        #expect(SessionCloser.command(for: working) != nil)
    }

    @Test("the short id is dropped once `claude agents` stops listing the session")
    func staleIdCleared() throws {
        var reducer = StateReducer()
        let id = "0c7d13a6-8762-4bcb-94c8-43a685f49d2d"
        reducer.applyAgents(
            agentsSnapshot([["id": "0c7d13a6", "sessionId": id, "kind": "background", "state": "blocked"]], at: .t0),
            now: .t0)
        #expect(reducer.sessions[id]?.agentId == "0c7d13a6")
        reducer.applyAgents(agentsSnapshot([], at: .t0.plus(1)), now: .t0.plus(1))
        #expect(reducer.sessions[id]?.agentId == nil)
        #expect(reducer.sessions[id].flatMap(SessionCloser.command(for:)) == nil)
    }

    @Test("a registry file doesn't flip a listed background session to interactive")
    func registryKeepsAgentsKind() throws {
        var reducer = StateReducer()
        let id = "0c7d13a6-8762-4bcb-94c8-43a685f49d2d"
        reducer.applyAgents(
            agentsSnapshot([["id": "0c7d13a6", "sessionId": id, "kind": "background", "state": "working"]], at: .t0),
            now: .t0)
        reducer.applyRegistry(
            [RegistryScan(rootId: ClaudeRoot.defaultId, rootExists: true, entries: [registryEntry(sessionId: id)])],
            now: .t0.plus(1))
        #expect(reducer.sessions[id]?.isBackground == true)
        #expect(reducer.sessions[id].flatMap(SessionCloser.command(for:)) != nil)
    }

    @Test(
        "the alert's error line loses colour codes, hyperlinks and control characters",
        arguments: [
            ("\u{1B}[31mNo session\u{1B}[0m\n2nd line", "No session"),
            ("\u{1B}]8;;https://x.test\u{07}link\u{1B}]8;;\u{07} text", "link text"),
            ("a\u{9B}31mb\u{80}c\u{7}d", "a31mbcd"),
            ("\n\n  spaced  \n", "spaced"),
            ("", nil),
        ] as [(String, String?)])
    func reasonCleaning(raw: String, expected: String?) {
        #expect(SessionCloser.reason(stderr: Data(raw.utf8)) == expected)
    }

    @Test("a background session that registered as a terminal still reads Background")
    func hostLabel() {
        #expect(session(kind: "background", agentId: "x", entrypoint: .cli).hostLabel == "Background")
        #expect(session(kind: "interactive", agentId: nil, entrypoint: .cli).hostLabel == "Terminal")
        #expect(session(kind: "interactive", agentId: nil, entrypoint: .claudeDesktop).hostLabel == "Desktop app")
    }
}

@Suite("Close Session — running claude stop", .serialized)
struct SessionCloserRunTests {
    func closer(_ fake: FakeClaude, root: ClaudeRoot, timeout: Duration = .seconds(5)) -> SessionCloser {
        SessionCloser(
            executable: fake.executable, environment: ["PATH": "/usr/bin:/bin"], roots: [root],
            homeDirectory: fake.temp.url, timeout: timeout)
    }

    @Test("success runs stop once, against the session's own root")
    func stops() async throws {
        let fake = try FakeClaude()
        let root = ClaudeRoot.make(path: fake.temp.url.appending(path: "other-root"), isDefault: false)
        let outcome = await closer(fake, root: root).run(.init(agentId: "0c7d13a6", rootId: root.id))
        #expect(outcome == .stopped)
        #expect(fake.calls() == ["stop 0c7d13a6 | \(root.path.path)"])
    }

    @Test("the standard ~/.claude root runs without CLAUDE_CONFIG_DIR")
    func standardRoot() async throws {
        let fake = try FakeClaude()
        let root = ClaudeRoot.make(path: fake.temp.url.appending(path: ".claude"), isDefault: true)
        let closer = SessionCloser(
            executable: fake.executable, environment: ["PATH": "/usr/bin:/bin", "CLAUDE_CONFIG_DIR": "/elsewhere"],
            roots: [root], homeDirectory: fake.temp.url)
        #expect(await closer.run(.init(agentId: "0c7d13a6", rootId: root.id)) == .stopped)
        #expect(fake.calls() == ["stop 0c7d13a6 | <standard>"])
    }

    @Test("a failure shows the CLI's first error line, without colour codes or control characters")
    func failureReason() async throws {
        let fake = try FakeClaude(
            stop: .fail(stderr: "\\033[31mNo background session 0c7d13a6\\033[0m\\a\\nmore", code: 1))
        let root = ClaudeRoot.make(path: fake.temp.url, isDefault: true)
        let outcome = await closer(fake, root: root).run(.init(agentId: "0c7d13a6", rootId: root.id))
        #expect(outcome == .failed("No background session 0c7d13a6"))
    }

    @Test("a silent failure reports the exit code")
    func failureCode() async throws {
        let fake = try FakeClaude(stop: .fail(stderr: "", code: 3))
        let root = ClaudeRoot.make(path: fake.temp.url, isDefault: true)
        let outcome = await closer(fake, root: root).run(.init(agentId: "0c7d13a6", rootId: root.id))
        #expect(outcome == .failed("claude stop exited with code 3"))
    }

    @Test("a hung stop times out instead of blocking")
    func timeout() async throws {
        let fake = try FakeClaude(stop: .hang)
        let root = ClaudeRoot.make(path: fake.temp.url, isDefault: true)
        let outcome = await closer(fake, root: root, timeout: .milliseconds(300))
            .run(.init(agentId: "0c7d13a6", rootId: root.id))
        #expect(outcome == .failed(SessionCloser.timedOutReason))
    }

    @Test("nothing runs for an invalid id, an unknown root or a missing CLI")
    func guards() async throws {
        let fake = try FakeClaude()
        let root = ClaudeRoot.make(path: fake.temp.url, isDefault: true)
        #expect(await closer(fake, root: root).run(.init(agentId: "--all", rootId: root.id)) == .notClosable)
        #expect(
            await closer(fake, root: root).run(.init(agentId: "0c7d13a6", rootId: "missing"))
                == .failed("its Claude folder isn't watched any more"))
        let noCLI = SessionCloser(executable: nil, environment: [:], roots: [root], homeDirectory: fake.temp.url)
        #expect(
            await noCLI.run(.init(agentId: "0c7d13a6", rootId: root.id)) == .failed("the claude command wasn't found"))
        #expect(fake.calls().isEmpty)
    }
}

@Suite("Close Session — pipeline", .serialized)
struct SessionCloserPipelineTests {
    let backgroundId = "0c7d13a6-8762-4bcb-94c8-43a685f49d2d"
    let interactiveId = "11111111-2222-4333-8444-555555555555"

    @Test("closing stops only the background session, then it leaves the office")
    func closeEndToEnd() async throws {
        let agents = """
            [{"id":"0c7d13a6","sessionId":"\(backgroundId)","kind":"background","state":"blocked","name":"Budget","cwd":"/tmp/b"},
             {"sessionId":"\(interactiveId)","kind":"interactive","status":"idle","pid":4242,"name":"Alpha"}]
            """
        let fake = try FakeClaude(agents: agents)
        let claude = fake.temp.url.appending(path: "c")
        try FileManager.default.createDirectory(
            at: claude.appending(path: "sessions"), withIntermediateDirectories: true)
        try registryJSON(pid: 4242, sessionId: interactiveId, status: "idle", name: "Alpha")
            .write(to: claude.appending(path: "sessions/4242.json"))
        let paths = Paths(
            kaishaHome: fake.temp.url.appending(path: "k"), appSupport: fake.temp.url.appending(path: "a"),
            claudeRoots: [ClaudeRoot.make(path: claude, isDefault: true)], homeDirectory: fake.temp.url)
        let pipeline = SessionPipeline(
            paths: paths, environment: ["PATH": fake.bin.path], liveness: FakeLiveness(alive: [4242]),
            enableIngest: false, prConfig: nil)
        // Keep the stream: dropping it ends it, and that stops the pipeline.
        let stream = await pipeline.snapshots()
        defer { withExtendedLifetime(stream) {} }

        let both = await waitFor(pipeline) { ids in ids.contains(backgroundId) && ids.contains(interactiveId) }
        let seen = await pipeline.lastSnapshot.map { snapshot in
            "\(snapshot.allSessions.map { "\($0.id.prefix(8)):\($0.activity.code)" }), "
                + "agents error: \(snapshot.health.agentsLastError ?? "none")"
        }
        try #require(both, "never saw both sessions; saw \(seen ?? "no snapshot")")

        // The real CLI must never run: the pipeline found the fake.
        #expect(await pipeline.diagnostics().health.claudeCLIPath == fake.executable.path)

        let confirmed = SessionCloser.Command(agentId: "0c7d13a6", rootId: ClaudeRoot.defaultId)
        #expect(await pipeline.closeSession(id: interactiveId, confirmed: confirmed) == .notClosable)
        #expect(await pipeline.closeSession(id: "unknown-session-id", confirmed: confirmed) == .notClosable)
        let other = SessionCloser.Command(agentId: "ffffffff", rootId: ClaudeRoot.defaultId)
        #expect(
            await pipeline.closeSession(id: backgroundId, confirmed: other)
                == .failed("it changed since you confirmed; try again"))
        #expect(fake.calls().isEmpty)

        try fake.setAgents(
            #"[{"sessionId":"\#(interactiveId)","kind":"interactive","status":"idle","pid":4242,"name":"Alpha"}]"#)
        #expect(await pipeline.closeSession(id: backgroundId, confirmed: confirmed) == .stopped)
        #expect(fake.calls().count == 1)
        #expect(fake.calls().first?.hasPrefix("stop 0c7d13a6 | ") == true)

        let gone = await waitFor(pipeline) { ids in !ids.contains(backgroundId) && ids.contains(interactiveId) }
        #expect(gone)
        await pipeline.stop()
    }

    /// Polls the pipeline's latest snapshot (never blocks on the stream) until `condition` holds
    /// for the ids that aren't leaving, or 10 s pass.
    private func waitFor(_ pipeline: SessionPipeline, _ condition: (Set<String>) -> Bool) async -> Bool {
        let deadline = ContinuousClock.now + .seconds(10)
        while ContinuousClock.now < deadline {
            let sessions = await pipeline.lastSnapshot?.allSessions ?? []
            if condition(Set(sessions.filter { !$0.isLeaving }.map(\.id))) { return true }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return false
    }
}
