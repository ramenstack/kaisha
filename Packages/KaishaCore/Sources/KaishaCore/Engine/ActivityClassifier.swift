import Foundation

/// Maps raw source signals to activities (PRD §9.4 "Signal → activity mapping").
public enum ActivityClassifier {
    /// Tier 0: the registry's coarse `status`.
    public static func activity(forRegistry status: RegistryEntry.Status) -> Activity? {
        switch status {
        case .busy: .thinking
        case .idle: .idle
        case .waiting: .needsAnswer
        case .other: nil
        }
    }

    /// Tier 0: one `claude agents --json` element.
    public static func activity(forAgent entry: AgentEntry) -> Activity? {
        let waitingFor = entry.waitingFor ?? ""
        if waitingFor.contains("permission") || waitingFor.contains("sandbox") {
            return .needsPermission(tool: nil)
        }
        if entry.status == "waiting" || entry.state == "blocked" {
            return .needsAnswer
        }
        if entry.state == "failed" {
            return .error(nil)
        }
        if entry.status == "busy" || entry.state == "working" {
            return .thinking
        }
        if entry.status == "idle" || entry.state == "done" || entry.state == "stopped" {
            return .idle
        }
        return nil
    }

    /// Tool name → activity (PRD §9.4). Unknown tools return nil (the session stays "thinking").
    public static func activity(forTool name: String, target: String? = nil) -> Activity? {
        if name.hasPrefix("mcp__") { return .running(target: target) }
        switch name {
        case "Edit", "Write", "MultiEdit", "NotebookEdit": return .coding(target: target)
        case "Bash", "BashOutput", "KillShell", "KillBash", "Monitor", "PowerShell": return .running(target: target)
        case "Read", "Grep", "Glob", "LS", "LSP", "WebFetch", "WebSearch", "ToolSearch", "NotebookRead":
            return .reading(target: target)
        case "Agent", "Task", "Workflow": return .delegating(count: 1)
        case "AskUserQuestion", "ExitPlanMode": return .needsAnswer
        default: return nil
        }
    }

    /// Tier 1: what one hook event does to a session (PRD §9.4 signal table).
    public static func effect(of event: HookEvent, target: String?) -> HookEffect {
        switch event.name {
        case .sessionStart:
            switch event.source {
            case nil, "startup": return .arrived
            case "compact": return .activity(.thinking)
            default: return .activity(.idle)
            }
        case .sessionEnd: return .ended
        case .userPromptSubmit, .postToolUse, .postToolUseFailure, .postCompact: return .activity(.thinking)
        case .preToolUse:
            return .activity(event.toolName.flatMap { activity(forTool: $0, target: target) } ?? .thinking)
        case .permissionRequest: return .activity(.needsPermission(tool: event.toolName))
        case .notification:
            switch event.notificationType {
            case "permission_prompt": return .activity(.needsPermission(tool: nil))
            case "elicitation_dialog", "elicitation_url_dialog", "agent_needs_input": return .activity(.needsAnswer)
            case "idle_prompt": return .activity(.idle)
            case "elicitation_complete", "elicitation_response": return .activity(.thinking)
            default: return .none  // auth, quota auto-resume and plugin notices don't change what the session is doing
            }
        case .stop: return .done
        case .stopFailure:
            return .activity(event.errorCode == "rate_limit" ? .rateLimited(resetsAt: nil) : .error(event.errorCode))
        case .subagentStart: return .subagent(delta: 1)
        case .subagentStop: return .subagent(delta: -1)
        case .preCompact: return .activity(.compacting)
        }
    }
}

/// What a hook event does to a session's state.
public enum HookEffect: Sendable, Equatable {
    case activity(Activity)
    /// `Stop`: bow (transient `done`), then idle.
    case done
    /// `SessionStart(startup)`: walk in from the elevator.
    case arrived
    /// `SessionEnd`: walk out.
    case ended
    case subagent(delta: Int)
    case none
}
