import Foundation
import Testing

@testable import KaishaCore

@Suite("claude agents --json")
struct AgentsSnapshotTests {
    @Test("captured live output parses")
    func capturedParses() throws {
        let snapshot = try #require(
            AgentsSnapshot.parse(try Fixture.data("agents/agents-live.json"), rootId: "default", capturedAt: .t0))
        #expect(!snapshot.entries.isEmpty)
        #expect(snapshot.entries.allSatisfy { Validate.isSessionId($0.sessionId) })
    }

    @Test("waiting fixture skips malformed elements and keeps unknown fields harmlessly")
    func waitingFixture() throws {
        let snapshot = try #require(
            AgentsSnapshot.parse(try Fixture.data("agents/agents-waiting.json"), rootId: "default", capturedAt: .t0))
        #expect(snapshot.entries.count == 6)
        #expect(snapshot.entries.first?.waitingFor == "permission prompt")
        #expect(snapshot.entries.first { $0.name == "Delta" }?.pid == nil)
    }

    @Test("non-array output is rejected", arguments: [#"{"sessions": []}"#, "", "garbage"])
    func rejectsNonArray(output: String) {
        #expect(AgentsSnapshot.parse(Data(output.utf8), rootId: "default", capturedAt: .t0) == nil)
    }
}

@Suite("Activity classifier")
struct ActivityClassifierTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let status: String?
        let state: String?
        let waitingFor: String?
        let expected: Activity?
        var testDescription: String { "\(status ?? "-")/\(state ?? "-")/\(waitingFor ?? "-")" }
    }

    @Test(
        "agents status, state and waitingFor map per PRD §9.4",
        arguments: [
            Case(status: "waiting", state: nil, waitingFor: "permission prompt", expected: .needsPermission(tool: nil)),
            Case(status: "waiting", state: nil, waitingFor: "sandbox request", expected: .needsPermission(tool: nil)),
            Case(status: "waiting", state: nil, waitingFor: "input needed", expected: .needsAnswer),
            Case(status: "waiting", state: nil, waitingFor: "dialog open", expected: .needsAnswer),
            Case(status: "waiting", state: nil, waitingFor: nil, expected: .needsAnswer),
            Case(status: nil, state: "blocked", waitingFor: nil, expected: .needsAnswer),
            Case(status: nil, state: "failed", waitingFor: nil, expected: .error(nil)),
            Case(status: "busy", state: nil, waitingFor: nil, expected: .thinking),
            Case(status: nil, state: "working", waitingFor: nil, expected: .thinking),
            Case(status: "idle", state: nil, waitingFor: nil, expected: .idle),
            Case(status: nil, state: "done", waitingFor: nil, expected: .idle),
            Case(status: nil, state: "stopped", waitingFor: nil, expected: .idle),
            Case(status: "mystery", state: nil, waitingFor: nil, expected: nil),
        ])
    func agentMapping(testCase: Case) throws {
        var object: [String: Any] = ["sessionId": "abcdef12-3456"]
        if let status = testCase.status { object["status"] = status }
        if let state = testCase.state { object["state"] = state }
        if let waitingFor = testCase.waitingFor { object["waitingFor"] = waitingFor }
        let data = try JSONSerialization.data(withJSONObject: object)
        let entry = try #require(AgentEntry(json: try JSONValue(data: data)))
        #expect(ActivityClassifier.activity(forAgent: entry) == testCase.expected)
    }

    @Test("registry status maps to coarse activity")
    func registryMapping() {
        #expect(ActivityClassifier.activity(forRegistry: .busy) == .thinking)
        #expect(ActivityClassifier.activity(forRegistry: .idle) == .idle)
        #expect(ActivityClassifier.activity(forRegistry: .waiting) == .needsAnswer)
        #expect(ActivityClassifier.activity(forRegistry: .other("x")) == nil)
    }

    @Test("needs-you covers exactly permission and question")
    func needsYou() {
        #expect(Activity.needsPermission(tool: nil).needsYou)
        #expect(Activity.needsAnswer.needsYou)
        #expect(!Activity.error(nil).needsYou)
        #expect(!Activity.thinking.needsYou)
    }
}

@Suite("Agents CLI environment")
struct AgentsEnvironmentTests {
    let home = URL(fileURLWithPath: "/Users/fixture", isDirectory: true)
    var standard: URL { home.appending(path: ".claude") }

    @Test("the standard root runs without CLAUDE_CONFIG_DIR, even if the app inherited one")
    func standardRoot() {
        let root = ClaudeRoot.make(path: standard, isDefault: true)
        let env = AgentsPoller.environment(
            for: root, base: ["CLAUDE_CONFIG_DIR": "/elsewhere", "PATH": "/bin"], standardRoot: standard)
        #expect(env["CLAUDE_CONFIG_DIR"] == nil)
        #expect(env["PATH"] == "/bin")
    }

    @Test("a test-override root marked default still isolates the CLI to that root")
    func overrideRoot() {
        let paths = Paths.resolve(environment: ["KAISHA_CLAUDE_ROOT": "/tmp/empty-root"], homeDirectory: home)
        let root = paths.claudeRoots[0]
        #expect(root.id == ClaudeRoot.defaultId)
        let env = AgentsPoller.environment(for: root, base: [:], standardRoot: standard)
        #expect(env["CLAUDE_CONFIG_DIR"] == "/tmp/empty-root")
    }

    @Test("extra CLAUDE_CONFIG_DIR roots are passed through")
    func extraRoot() {
        let root = ClaudeRoot.make(path: URL(fileURLWithPath: "/Users/fixture/work-claude"), isDefault: false)
        let env = AgentsPoller.environment(for: root, base: [:], standardRoot: standard)
        #expect(env["CLAUDE_CONFIG_DIR"] == "/Users/fixture/work-claude")
    }
}
