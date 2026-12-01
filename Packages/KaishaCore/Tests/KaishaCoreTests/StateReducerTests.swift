import Foundation
import Testing

@testable import KaishaCore

@Suite("State reducer")
struct StateReducerTests {
    let root = ClaudeRoot.defaultId
    let idA = "aaaaaaaa-0000-4000-8000-000000000001"
    let idB = "bbbbbbbb-0000-4000-8000-000000000002"

    func scan(_ entries: [RegistryEntry]) -> [RegistryScan] {
        [RegistryScan(rootId: root, rootExists: true, entries: entries)]
    }

    @Test("sessions present at first load are seated directly with their registry state")
    func initialLoad() {
        var reducer = StateReducer()
        reducer.applyRegistry(scan([registryEntry(sessionId: idA, status: "busy")]), now: .t0)
        #expect(reducer.sessions[idA]?.activity == .thinking)
    }

    @Test("a session that appears later arrives, then settles")
    func arrives() {
        var reducer = StateReducer()
        reducer.applyRegistry(scan([]), now: .t0)
        reducer.applyRegistry(scan([registryEntry(sessionId: idA, status: "busy")]), now: .t0.plus(1))
        #expect(reducer.sessions[idA]?.activity == .arriving)
        reducer.tick(now: .t0.plus(4))
        #expect(reducer.sessions[idA]?.activity == .thinking)
    }

    @Test("an agents permission prompt beats a busy registry and counts as needs-you")
    func permissionBeatsBusy() {
        var reducer = StateReducer()
        reducer.applyRegistry(scan([registryEntry(sessionId: idA, status: "busy")]), now: .t0)
        reducer.applyAgents(
            agentsSnapshot(
                [["sessionId": idA, "status": "waiting", "waitingFor": "permission prompt"]], at: .t0.plus(1)),
            now: .t0.plus(1))
        #expect(reducer.sessions[idA]?.activity == .needsPermission(tool: nil))
        #expect(reducer.needsYouCount == 1)
    }

    @Test("a registry status change overrides an older agents opinion")
    func registryChangeInvalidatesAgents() {
        var reducer = StateReducer()
        reducer.applyRegistry(scan([registryEntry(sessionId: idA, status: "busy")]), now: .t0)
        reducer.applyAgents(
            agentsSnapshot([["sessionId": idA, "status": "waiting", "waitingFor": "input needed"]], at: .t0.plus(1)),
            now: .t0.plus(1))
        #expect(reducer.sessions[idA]?.activity == .needsAnswer)

        reducer.applyRegistry(scan([registryEntry(sessionId: idA, status: "idle")]), now: .t0.plus(2))
        #expect(reducer.sessions[idA]?.activity == .done)
        #expect(reducer.needsYouCount == 0)
    }

    @Test("busy to idle shows a transient bow, then idle")
    func doneTransient() {
        var reducer = StateReducer()
        reducer.applyRegistry(scan([registryEntry(sessionId: idA, status: "busy")]), now: .t0)
        reducer.applyRegistry(scan([registryEntry(sessionId: idA, status: "idle")]), now: .t0.plus(10))
        #expect(reducer.sessions[idA]?.activity == .done)
        reducer.tick(now: .t0.plus(15))
        #expect(reducer.sessions[idA]?.activity == .idle)
    }

    @Test("needs-you is never hidden by a transient")
    func transientDoesNotHideNeedsYou() {
        var reducer = StateReducer()
        reducer.applyRegistry(scan([]), now: .t0)
        reducer.applyRegistry(scan([registryEntry(sessionId: idA, status: "busy")]), now: .t0.plus(1))
        reducer.applyAgents(
            agentsSnapshot(
                [["sessionId": idA, "status": "waiting", "waitingFor": "permission prompt"]], at: .t0.plus(1.5)),
            now: .t0.plus(1.5))
        #expect(reducer.sessions[idA]?.activity == .needsPermission(tool: nil))
    }

    @Test("stale agents data expires after the freshness window")
    func staleAgentsExpire() {
        var reducer = StateReducer()
        reducer.applyRegistry(scan([registryEntry(sessionId: idA, status: "busy")]), now: .t0)
        reducer.applyAgents(
            agentsSnapshot([["sessionId": idA, "status": "waiting", "waitingFor": "input needed"]], at: .t0),
            now: .t0)
        reducer.tick(now: .t0.plus(16))
        #expect(reducer.sessions[idA]?.activity == .thinking)
    }

    @Test("long idle becomes a nap")
    func napping() {
        var reducer = StateReducer()
        reducer.applyRegistry(scan([registryEntry(sessionId: idA, status: "idle")]), now: .t0)
        reducer.tick(now: .t0.plus(14 * 60))
        #expect(reducer.sessions[idA]?.activity == .idle)
        reducer.tick(now: .t0.plus(15 * 60 + 1))
        #expect(reducer.sessions[idA]?.activity == .napping)
    }

    @Test("a vanished session leaves, then is removed")
    func leaving() {
        var reducer = StateReducer()
        reducer.applyRegistry(scan([registryEntry(sessionId: idA), registryEntry(pid: 200, sessionId: idB)]), now: .t0)
        reducer.applyRegistry(scan([registryEntry(sessionId: idA)]), now: .t0.plus(1))
        #expect(reducer.sessions[idB]?.activity == .leaving)
        reducer.tick(now: .t0.plus(5))
        #expect(reducer.sessions[idB] == nil)
        #expect(reducer.sessions[idA] != nil)
    }

    @Test("background sessions known only to agents are tracked")
    func backgroundOnly() throws {
        var reducer = StateReducer()
        reducer.applyRegistry(scan([]), now: .t0)
        let snapshot = try #require(
            AgentsSnapshot.parse(try Fixture.data("agents/agents-waiting.json"), rootId: root, capturedAt: .t0))
        reducer.applyAgents(snapshot, now: .t0)
        let delta = try #require(reducer.sessions.values.first { $0.name == "Delta" })
        #expect(delta.activity == .arriving || delta.activity == .needsAnswer)
        reducer.tick(now: .t0.plus(3))
        let settled = try #require(reducer.sessions[delta.id])
        #expect(settled.activity == .needsAnswer)
        #expect(reducer.needsYouCount == 4)  // Alpha, Beta, Delta, Zeta
    }

    @Test("ordered sessions follow start time")
    func ordering() {
        var reducer = StateReducer()
        reducer.applyRegistry(
            scan([
                registryEntry(pid: 1, sessionId: idB, startedAt: 2_000),
                registryEntry(pid: 2, sessionId: idA, startedAt: 1_000),
            ]), now: .t0)
        #expect(reducer.orderedSessions.map(\.id) == [idA, idB])
    }

    @Test("a transcript's in-flight tool refines busy, never idle, and goes stale")
    func transcriptRefinement() {
        var reducer = StateReducer()
        reducer.applyRegistry(scan([registryEntry(sessionId: idA, status: "busy")]), now: .t0)
        var info = TranscriptSessionInfo(rootId: root, sessionId: idA)
        info.inFlightTool = "Edit"
        info.inFlightSince = .t0
        info.gitBranch = "feature/x"
        info.model = "claude-opus-5-5"
        info.promptCache = PromptCache(refreshedAt: .t0, ttl: PromptCache.oneHour)
        reducer.applyTranscript([info], now: .t0)
        #expect(reducer.sessions[idA]?.activity == .coding(target: nil))
        #expect(reducer.sessions[idA]?.gitBranch == "feature/x")
        #expect(reducer.sessions[idA]?.model == "claude-opus-5-5")
        #expect(reducer.sessions[idA]?.promptCache == PromptCache(refreshedAt: .t0, ttl: PromptCache.oneHour))

        reducer.tick(now: .t0.plus(11 * 60))
        #expect(reducer.sessions[idA]?.activity == .thinking)

        reducer.applyRegistry(scan([registryEntry(sessionId: idA, status: "idle")]), now: .t0.plus(12 * 60))
        reducer.applyTranscript([info], now: .t0.plus(12 * 60))
        #expect(reducer.sessions[idA]?.activity != .coding(target: nil))
    }

    @Test(
        "tool names map to activities",
        arguments: [
            ("Edit", Activity.coding(target: nil)), ("Bash", .running(target: nil)),
            ("mcp__github__create_pr", .running(target: nil)), ("Grep", .reading(target: nil)),
            ("Agent", .delegating(count: 1)), ("AskUserQuestion", .needsAnswer), ("ExitPlanMode", .needsAnswer),
        ])
    func toolMapping(tool: String, expected: Activity) {
        #expect(ActivityClassifier.activity(forTool: tool) == expected)
    }

    @Test("unknown tools leave the session thinking")
    func unknownTool() {
        #expect(ActivityClassifier.activity(forTool: "TodoWrite") == nil)
    }
}
