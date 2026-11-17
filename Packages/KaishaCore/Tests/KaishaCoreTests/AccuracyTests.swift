import Foundation
import Testing

@testable import KaishaCore

/// Replays a scripted ground-truth day (`Fixtures/accuracy/timeline.json`, 50 transitions)
/// through the real reducer, feeding each source the way it behaves live — the registry within
/// ~0.3 s, `claude agents` every 10 s (2 s while someone needs you), transcript tool_use ~1 s
/// after it starts, hooks ~50 ms — and scores how often the office shows the truth (PRD §3).
@Suite("State accuracy")
struct AccuracyTests {
    struct Segment: Decodable {
        let state: String
        let seconds: Double
        let tool: String?
    }

    enum Mode { case zeroConfig, enhanced }

    static let sessionId = "acc00000-0000-4000-8000-000000000001"
    static let step = 0.25

    static func timeline() throws -> [Segment] {
        try JSONDecoder().decode([Segment].self, from: try Fixture.data("accuracy/timeline.json"))
    }

    @Test("zero-config is right for at least 85% of transitions (within 12 s)")
    func zeroConfig() throws {
        let score = try Self.run(.zeroConfig)
        print("Accuracy zero-config: \(score.correct)/\(score.total), strict time-weighted \(score.timeWeighted)")
        #expect(Double(score.correct) / Double(score.total) >= 0.85)
    }

    @Test("Enhanced Mode is right for at least 95% of transitions (within 3 s)")
    func enhanced() throws {
        let score = try Self.run(.enhanced)
        print("Accuracy Enhanced: \(score.correct)/\(score.total), strict time-weighted \(score.timeWeighted)")
        #expect(Double(score.correct) / Double(score.total) >= 0.95)
    }

    // MARK: Simulation

    struct Score {
        var correct = 0
        var total = 0
        var missed: [String] = []
        /// Strict: share of all instants showing the right class, with no grace period at all.
        var timeWeighted = 0.0
    }

    static func run(_ mode: Mode) throws -> Score {
        let segments = try timeline()
        var starts: [Double] = []
        var clock = 0.0
        for segment in segments {
            starts.append(clock)
            clock += segment.seconds
        }
        let end = clock

        var reducer = StateReducer()
        reducer.applyRegistry(scan(status: "idle"), now: .t0)
        var displayed: [(time: Double, activity: Activity)] = []
        var nextPoll = 0.0
        var applied = Set<String>()

        var time = 0.0
        while time < end {
            let now = Date.t0.plus(time)
            let index = starts.lastIndex { $0 <= time } ?? 0
            let since = time - starts[index]
            let segment = segments[index]
            let previous = index > 0 ? segments[index - 1] : nil

            // Registry: busy/idle within 0.3 s of a change.
            if since >= 0.3, applied.insert("registry-\(index)").inserted {
                reducer.applyRegistry(scan(status: segment.state == "idle" ? "idle" : "busy"), now: now)
            }
            // Transcript: the in-flight tool_use shows ~1 s after it starts; a result clears it.
            if since >= 1.0, applied.insert("transcript-\(index)").inserted {
                var info = TranscriptSessionInfo(rootId: ClaudeRoot.defaultId, sessionId: sessionId)
                info.inFlightTool = transcriptTool(segment)
                info.inFlightSince = info.inFlightTool == nil ? nil : now
                reducer.applyTranscript([info], now: now)
            }
            // Hooks (Enhanced only), ~50 ms after the transition.
            if mode == .enhanced, since >= 0.05, applied.insert("hooks-\(index)").inserted {
                for event in hooks(into: segment, from: previous) {
                    reducer.applyHook(event, target: nil, now: now)
                }
            }
            // `claude agents --json`: every 10 s, every 2 s while someone needs you.
            if time >= nextPoll {
                reducer.applyAgents(agentsSnapshot([agentEntry(segment)], at: now), now: now)
                nextPoll = time + (reducer.needsYouCount > 0 ? 2 : 10)
            }
            reducer.tick(now: now)
            displayed.append((time, reducer.sessions[sessionId]?.activity ?? .unknown))
            time += step
        }

        // A transition counts when, from the budget on (or the segment's last instant if it's
        // shorter), the office shows the right class until the next transition.
        let budget = mode == .enhanced ? 3.0 : 12.0
        var score = Score()
        for index in 1..<segments.count {
            let start = starts[index]
            let stop = start + segments[index].seconds
            let from = min(start + budget, stop - step)
            let truth = expected(segments[index], mode: mode)
            let window = displayed.filter { $0.time >= from && $0.time < stop }
            let ok = !window.isEmpty && window.allSatisfy { shown(class: $0.activity, mode: mode) == truth }
            score.total += 1
            if ok { score.correct += 1 } else { score.missed.append("#\(index) \(segments[index].state)") }
        }
        let right = displayed.filter { sample in
            let index = starts.lastIndex { $0 <= sample.time } ?? 0
            return shown(class: sample.activity, mode: mode) == expected(segments[index], mode: mode)
        }
        score.timeWeighted = Double(right.count) / Double(max(1, displayed.count))
        return score
    }

    // MARK: Sources

    static func scan(status: String) -> [RegistryScan] {
        [
            RegistryScan(
                rootId: ClaudeRoot.defaultId, rootExists: true,
                entries: [registryEntry(pid: 4242, sessionId: sessionId, status: status)])
        ]
    }

    static func agentEntry(_ segment: Segment) -> [String: Any] {
        switch segment.state {
        case "idle": ["sessionId": sessionId, "status": "idle", "state": "done"]
        case "needsPermission": ["sessionId": sessionId, "status": "waiting", "waitingFor": "permission prompt"]
        case "needsAnswer": ["sessionId": sessionId, "status": "waiting", "waitingFor": "input needed"]
        default: ["sessionId": sessionId, "status": "busy", "state": "working"]
        }
    }

    /// The tool whose tool_use is unanswered during this segment, if any.
    static func transcriptTool(_ segment: Segment) -> String? {
        switch segment.state {
        case "reading", "coding", "running", "delegating", "needsPermission", "needsAnswer": segment.tool
        default: nil
        }
    }

    static func hook(_ name: String, tool: String? = nil) -> HookEvent? {
        var payload: [String: JSONValue] = ["session_id": .string(sessionId), "hook_event_name": .string(name)]
        if let tool { payload["tool_name"] = .string(tool) }
        return HookEvent(payload: payload, receivedAt: .t0)
    }

    /// The hooks the agent CLI fires for a transition (approving a permission fires none).
    static func hooks(into next: Segment, from previous: Segment?) -> [HookEvent] {
        let toolStates: Set = ["reading", "coding", "running", "delegating", "needsPermission", "needsAnswer"]
        var names: [(String, String?)] = []
        let previousTool = previous.flatMap { toolStates.contains($0.state) ? $0.tool : nil }
        let approved = previous?.state == "needsPermission" && previous?.tool == next.tool
        if let previousTool, !approved {
            names.append(("PostToolUse", previousTool))
            if previous?.state == "delegating" { names.append(("SubagentStop", nil)) }
        }
        switch next.state {
        case "thinking":
            if previous?.state == "idle" { names.append(("UserPromptSubmit", nil)) }
            if previous?.state == "compacting" { names.append(("PostCompact", nil)) }
        case "reading", "coding", "running":
            if !approved { names.append(("PreToolUse", next.tool)) }
        case "delegating":
            names.append(("PreToolUse", next.tool))
            names.append(("SubagentStart", nil))
        case "needsPermission":
            names.append(("PreToolUse", next.tool))
            names.append(("PermissionRequest", next.tool))
        case "needsAnswer":
            names.append(("PreToolUse", next.tool))
        case "idle":
            names.append(("Stop", nil))
        case "compacting":
            names.append(("PreCompact", nil))
        default:
            break
        }
        return names.compactMap { hook($0.0, tool: $0.1) }
    }

    // MARK: Scoring classes

    static func expected(_ segment: Segment, mode: Mode) -> String {
        switch segment.state {
        case "needsPermission": "permission"
        case "needsAnswer": "question"
        case "idle": "idle"
        default: mode == .enhanced ? segment.state : "working"
        }
    }

    static func shown(class activity: Activity, mode: Mode) -> String {
        switch activity {
        case .needsPermission: "permission"
        case .needsAnswer: "question"
        case .idle, .napping, .done, .waitingOnPR: "idle"
        default: mode == .enhanced ? activity.code : "working"
        }
    }
}
