import Foundation

/// What a session is doing right now — the single value the office renders (PRD §9.4).
public enum Activity: Sendable, Equatable, Hashable {
    case arriving
    case leaving
    case thinking
    /// Edit, Write, MultiEdit, NotebookEdit
    case coding(target: String?)
    /// Bash, BashOutput, KillShell, Monitor, MCP tools
    case running(target: String?)
    /// Read, Grep, Glob, LS, LSP, WebFetch, WebSearch, ToolSearch
    case reading(target: String?)
    /// Agent/Task/Workflow subagents in flight
    case delegating(count: Int)
    case needsPermission(tool: String?)
    /// AskUserQuestion, ExitPlanMode, elicitation, "input needed"
    case needsAnswer
    case waitingOnPR(PRStatus)
    case idle
    /// Idle for longer than the nap threshold.
    case napping
    /// Turn just finished (transient).
    case done
    case error(String?)
    case compacting
    case rateLimited(resetsAt: Date?)
    case unknown

    /// Higher wins when sources disagree (PRD §9.4 precedence list).
    public var precedence: Int {
        switch self {
        case .needsPermission: 100
        case .needsAnswer: 90
        case .error: 80
        case .rateLimited: 70
        case .compacting: 60
        case .coding, .running, .reading, .delegating: 50
        case .thinking: 40
        case .waitingOnPR: 30
        case .done: 20
        case .napping: 15
        case .idle: 10
        case .arriving, .leaving: 5
        case .unknown: 0
        }
    }

    /// "Needs you" = needsPermission ∪ needsAnswer (drives the menu bar badge).
    public var needsYou: Bool {
        switch self {
        case .needsPermission, .needsAnswer: true
        default: false
        }
    }

    /// Stable identifier used in snapshots, logs and the animation catalog.
    public var code: String {
        switch self {
        case .arriving: "arriving"
        case .leaving: "leaving"
        case .thinking: "thinking"
        case .coding: "coding"
        case .running: "running"
        case .reading: "reading"
        case .delegating: "delegating"
        case .needsPermission: "needsPermission"
        case .needsAnswer: "needsAnswer"
        case .waitingOnPR: "waitingOnPR"
        case .idle: "idle"
        case .napping: "napping"
        case .done: "done"
        case .error: "error"
        case .compacting: "compacting"
        case .rateLimited: "rateLimited"
        case .unknown: "unknown"
        }
    }

    /// Short human description for menus, cards and VoiceOver.
    public var label: String {
        switch self {
        case .arriving: "Arriving"
        case .leaving: "Leaving"
        case .thinking: "Thinking"
        case .coding(let target): target.map { "Editing \($0)" } ?? "Coding"
        case .running(let target): target.map { "Running \($0)" } ?? "Running a command"
        case .reading(let target): target.map { "Reading \($0)" } ?? "Reading"
        case .delegating(let count): count > 1 ? "Delegating to \(count) helpers" : "Delegating"
        case .needsPermission(let tool): tool.map { "Needs your OK for \($0)" } ?? "Needs your OK"
        case .needsAnswer: "Has a question for you"
        case .waitingOnPR(let pr): "Waiting on PR #\(pr.number)" + pr.badgeSuffix
        case .idle: "Idle"
        case .napping: "Napping"
        case .done: "Done"
        case .error: "Hit an error"
        case .compacting: "Compacting context"
        case .rateLimited: "Rate-limited"
        case .unknown: "Unknown"
        }
    }
}

extension Activity {
    /// The label without any tool target — safe for the widget and VoiceOver (PRD §13.5).
    public var genericLabel: String {
        switch self {
        case .coding: "Coding"
        case .running: "Running a command"
        case .reading: "Reading"
        case .needsPermission(let tool): tool.map { "Needs your OK for \($0)" } ?? "Needs your OK"
        default: label
        }
    }
}
