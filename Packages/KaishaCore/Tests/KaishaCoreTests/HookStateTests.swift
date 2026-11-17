import Foundation
import Testing

@testable import KaishaCore

@Suite("Hook → activity mapping")
struct HookMappingTests {
    @Test(
        "every documented event maps per PRD §9.4",
        arguments: [
            ("SessionStart.json", HookEffect.arrived), ("SessionEnd.json", .ended),
            ("UserPromptSubmit.json", .activity(.thinking)), ("PreToolUse.json", .activity(.running(target: "T"))),
            ("PreToolUse-WebFetch.json", .activity(.reading(target: "T"))),
            ("PreToolUse-AskUserQuestion.json", .activity(.needsAnswer)),
            ("PreToolUse-Agent.json", .activity(.delegating(count: 1))), ("PostToolUse.json", .activity(.thinking)),
            ("PostToolUseFailure.json", .activity(.thinking)),
            ("PermissionRequest.json", .activity(.needsPermission(tool: "Write"))),
            ("Notification.json", .activity(.needsPermission(tool: nil))),
            ("Notification-elicitation.json", .activity(.needsAnswer)), ("Notification-idle.json", .activity(.idle)),
            ("Stop.json", .done), ("StopFailure.json", .activity(.rateLimited(resetsAt: nil))),
            ("SubagentStart.json", .subagent(delta: 1)), ("SubagentStop.json", .subagent(delta: -1)),
            ("PreCompact.json", .activity(.compacting)), ("PostCompact.json", .activity(.thinking)),
        ])
    func mapping(fixture: String, expected: HookEffect) throws {
        #expect(ActivityClassifier.effect(of: try HookFixtures.event(fixture), target: "T") == expected)
    }

    @Test("other StopFailure errors are errors; unknown notifications change nothing")
    func otherCodes() throws {
        var failure = try HookFixtures.event("StopFailure.json")
        failure.errorCode = "server_error"
        #expect(ActivityClassifier.effect(of: failure, target: nil) == .activity(.error("server_error")))
        var notice = try HookFixtures.event("Notification.json")
        notice.notificationType = "auth_success"
        #expect(ActivityClassifier.effect(of: notice, target: nil) == HookEffect.none)
    }
}

@Suite("Hook signals in the reducer")
struct HookReducerTests {
    let id = "11111111-2222-4333-8444-555555555555"
    let root = ClaudeRoot.defaultId

    func reducer(status: String = "busy") -> StateReducer {
        var reducer = StateReducer()
        reducer.applyRegistry(
            [RegistryScan(rootId: root, rootExists: true, entries: [registryEntry(sessionId: id, status: status)])],
            now: .t0)
        return reducer
    }

    func hook(_ fixture: String) throws -> HookEvent { try HookFixtures.event(fixture) }

    @Test("a permission request shows within the same event, with its tool and target")
    func permission() throws {
        var state = reducer()
        state.applyHook(try hook("PermissionRequest.json"), target: "hello.txt", now: .t0.plus(1))
        #expect(state.sessions[id]?.activity == .needsPermission(tool: "Write"))
        #expect(state.sessions[id]?.toolTarget == "hello.txt")
        #expect(state.needsYouCount == 1)
        // The follow-up notification keeps the tool name.
        state.applyHook(try hook("Notification.json"), target: nil, now: .t0.plus(7))
        #expect(state.sessions[id]?.activity == .needsPermission(tool: "Write"))
    }

    @Test("approving (PostToolUse) clears needs-you immediately")
    func approved() throws {
        var state = reducer()
        state.applyHook(try hook("PermissionRequest.json"), target: nil, now: .t0.plus(1))
        state.applyHook(try hook("PostToolUse.json"), target: nil, now: .t0.plus(3))
        #expect(state.sessions[id]?.activity == .thinking)
        #expect(state.needsYouCount == 0)
    }

    @Test("a denied prompt with no follow-up hook is cleared by a newer agents reading")
    func deniedPrompt() throws {
        var state = reducer()
        state.applyHook(try hook("PermissionRequest.json"), target: nil, now: .t0.plus(1))
        // Within the grace window an agents poll that still says busy doesn't override.
        state.applyAgents(agentsSnapshot([["sessionId": id, "status": "busy"]], at: .t0.plus(2)), now: .t0.plus(2))
        #expect(state.sessions[id]?.activity.needsYou == true)
        state.applyAgents(agentsSnapshot([["sessionId": id, "status": "busy"]], at: .t0.plus(10)), now: .t0.plus(10))
        #expect(state.sessions[id]?.activity == .thinking)
    }

    @Test("hook tool activity is more precise than tier 0 and goes stale after 120 s")
    func toolWork() throws {
        var state = reducer()
        state.applyHook(try hook("PreToolUse.json"), target: "npm", now: .t0.plus(1))
        #expect(state.sessions[id]?.activity == .running(target: "npm"))
        state.applyAgents(agentsSnapshot([["sessionId": id, "status": "busy"]], at: .t0.plus(20)), now: .t0.plus(20))
        #expect(state.sessions[id]?.activity == .running(target: "npm"))  // consistent: still running
        state.tick(now: .t0.plus(125))
        #expect(state.sessions[id]?.activity == .thinking)
        #expect(state.sessions[id]?.toolTarget == nil)
    }

    @Test("an interrupted turn (registry turns idle, no Stop hook) clears stale tool work")
    func interrupted() throws {
        var state = reducer()
        state.applyHook(try hook("PreToolUse.json"), target: nil, now: .t0.plus(1))
        state.applyRegistry(
            [RegistryScan(rootId: root, rootExists: true, entries: [registryEntry(sessionId: id, status: "idle")])],
            now: .t0.plus(30))
        state.tick(now: .t0.plus(40))
        #expect(state.sessions[id]?.activity == .idle)
    }

    @Test("Stop bows, then idles; subagents count up and down")
    func stopAndSubagents() throws {
        var state = reducer()
        state.applyHook(try hook("UserPromptSubmit.json"), target: nil, now: .t0.plus(1))
        state.applyHook(try hook("SubagentStart.json"), target: nil, now: .t0.plus(2))
        state.applyHook(try hook("SubagentStart.json"), target: nil, now: .t0.plus(2))
        #expect(state.sessions[id]?.activity == .delegating(count: 2))
        state.applyHook(try hook("SubagentStop.json"), target: nil, now: .t0.plus(3))
        #expect(state.sessions[id]?.activity == .delegating(count: 1))
        state.applyHook(try hook("Stop.json"), target: nil, now: .t0.plus(4))
        #expect(state.sessions[id]?.activity == .done)
        #expect(state.sessions[id]?.subagentCount == 0)
        state.tick(now: .t0.plus(9))
        #expect(state.sessions[id]?.activity == .idle)
    }

    @Test("SessionEnd walks the session out even before the registry notices")
    func sessionEnd() throws {
        var state = reducer()
        state.applyHook(try hook("SessionEnd.json"), target: nil, now: .t0.plus(1))
        #expect(state.sessions[id]?.activity == .leaving)
        state.tick(now: .t0.plus(5))
        #expect(state.sessions[id] == nil)
    }

    @Test("hooks that arrive before the session is discovered apply on discovery")
    func earlyHook() throws {
        var state = StateReducer()
        state.applyRegistry([RegistryScan(rootId: root, rootExists: true, entries: [])], now: .t0)
        state.applyHook(try hook("PermissionRequest.json"), target: nil, now: .t0.plus(1))
        state.applyRegistry(
            [RegistryScan(rootId: root, rootExists: true, entries: [registryEntry(sessionId: id, status: "busy")])],
            now: .t0.plus(2))
        state.tick(now: .t0.plus(6))
        #expect(state.sessions[id]?.activity == .needsPermission(tool: "Write"))
    }

    @Test("status line details land on the session")
    func statusLine() throws {
        var state = reducer()
        let payload = try #require(PayloadMinimizer.statusLine(try Fixture.data("statusline/full.json")))
        let body = IngestEnvelope.body(kind: .statusline, payload: payload, sentAt: .t0, bridgeVersion: "t")
        guard case .statusLine(let snapshot) = try #require(IngestEvent.decode(body, receivedAt: .t0)) else { return }
        state.applyStatusLine(snapshot, now: .t0)
        #expect(state.sessions[id]?.contextPercentage == 42.5)
        #expect(state.sessions[id]?.modelDisplayName == "Opus 5.5")
    }

    @Test(
        "compatibility between the last hook and a newer tier-0 reading",
        arguments: [
            (Activity.needsPermission(tool: nil), Activity.thinking, false),
            (.needsPermission(tool: nil), .needsPermission(tool: nil), true), (.coding(target: nil), .thinking, true),
            (.coding(target: nil), .idle, false), (.idle, .thinking, false), (.idle, .idle, true),
        ])
    func compatibility(hook: Activity, tierZero: Activity, expected: Bool) {
        #expect(StateReducer.compatible(hook: hook, tierZero: tierZero) == expected)
    }
}

@Suite("Redactor")
struct RedactorTests {
    func target(_ tool: String?, _ hints: ToolInputHints, _ privacy: ToolTargetPrivacy = .redacted) -> String? {
        Redactor.target(tool: tool, hints: hints, privacy: privacy, homeDirectory: "/Users/fixture")
    }

    @Test(
        "commands show only the program, never arguments or secrets",
        arguments: [
            ("npm test --token=sk-live-123", "npm"), ("API_KEY=sk-abc OTHER=1 npm publish", "npm"),
            ("sudo -E /usr/local/bin/aws s3 cp x s3://b --secret y", "aws"), ("cd app && make deploy", "cd"),
            ("env FOO=bar python3 -c 'print(1)'", "python3"), ("  git push origin main", "git"),
        ])
    func commands(command: String, expected: String) {
        #expect(target("Bash", ToolInputHints(command: command)) == expected)
    }

    @Test("files show the basename; URLs show the host only")
    func filesAndURLs() {
        #expect(target("Edit", ToolInputHints(filePath: "/Users/fixture/clients/acme/secrets/.env")) == ".env")
        #expect(
            target("WebFetch", ToolInputHints(url: "https://user:pass@api.example.com/v1?token=x")) == "api.example.com"
        )
        #expect(target("WebFetch", ToolInputHints(url: "not a url")) == nil)
        #expect(target("Grep", ToolInputHints(pattern: "API_KEY")) == nil)
        #expect(target("mcp__github__create_pull_request", ToolInputHints()) == "github")
    }

    @Test("full shows home-abbreviated paths and clamped commands; off shows nothing")
    func modes() {
        #expect(target("Edit", ToolInputHints(filePath: "/Users/fixture/p/a.swift"), .full) == "~/p/a.swift")
        let long = String(repeating: "x", count: 500)
        #expect((target("Bash", ToolInputHints(command: long), .full)?.count ?? 0) <= 120)
        #expect(target("Edit", ToolInputHints(filePath: "/a/b"), .off) == nil)
    }

    @Test("control characters never reach the screen")
    func control() {
        #expect(target("Edit", ToolInputHints(filePath: "/p/evil\u{1B}[31mname\n.txt")) == "evil[31mname.txt")
    }
}
