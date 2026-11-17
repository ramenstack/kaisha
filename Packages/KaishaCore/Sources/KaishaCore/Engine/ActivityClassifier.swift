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
}
