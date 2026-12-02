import Foundation

/// Everything the UI needs about one session. Built by `StateReducer`.
public struct SessionState: Sendable, Equatable, Identifiable {
    public let id: String
    public let rootId: String
    public internal(set) var pid: Int32?
    public internal(set) var name: String
    public internal(set) var cwd: String
    public internal(set) var entrypoint: Entrypoint
    public internal(set) var kind: String?
    /// The short id `claude agents --json` lists (what `claude stop` and `claude attach` take).
    public internal(set) var agentId: String?
    /// Background sessions' `state` from `claude agents`: `working`, `blocked`, `done`, `failed`, `stopped`.
    public internal(set) var agentState: String?
    public internal(set) var tmux: String?
    public internal(set) var hostSessionId: String?
    public internal(set) var startedAt: Date?
    public internal(set) var activity: Activity
    public internal(set) var activitySince: Date
    public internal(set) var waitingFor: String?
    /// Desk 0 is nearest the bucho's desk; `nil` means overflow ("in the break room").
    public internal(set) var deskIndex: Int?
    /// From the transcript (FR-3).
    public internal(set) var gitBranch: String?
    public internal(set) var model: String?
    /// When the prompt cache goes cold, from the transcript (FR-34).
    public internal(set) var promptCache: PromptCache?
    /// Tokens and estimated cost (FR-15); filled in by the pipeline.
    public internal(set) var usage: SessionUsage?
    /// Redacted target of the current tool (FR-11), from hooks. Display only.
    public internal(set) var toolTarget: String?
    /// From the status line (Enhanced Mode).
    public internal(set) var contextPercentage: Double?
    public internal(set) var modelDisplayName: String?
    /// The open pull request for this session's branch (FR-12).
    public internal(set) var pr: PRStatus?
    /// Subagents in flight (SubagentStart − SubagentStop).
    public internal(set) var subagentCount = 0
    /// When the session last stopped working, as best Kaisha knows; nil while it works or needs you.
    /// Claude Code's own registry status time when the registry says idle (so it survives a Kaisha
    /// relaunch), else when Kaisha first saw it idle. Drives the waiting room (FR-32).
    public internal(set) var idleStartedAt: Date?

    // Source signals (module-internal bookkeeping for the reducer).
    var registryActivity: Activity?
    var registryStatus: RegistryEntry.Status?
    var agentsActivity: Activity?
    var agentsAt: Date?
    var inRegistry = false
    var inAgents = false
    var hookActivity: Activity?
    var hookAt: Date?
    var hookEnded = false
    var registryChangedAt: Date?
    var transcriptActivity: Activity?
    var transcriptAt: Date?
    var transient: Activity?
    var transientUntil: Date?
    var idleSince: Date?
    /// The registry's `statusUpdatedAt`: when Claude Code last changed this session's status.
    var registryStatusAt: Date?

    init(id: String, rootId: String, name: String, cwd: String, entrypoint: Entrypoint, activity: Activity, now: Date) {
        self.id = id
        self.rootId = rootId
        self.name = name
        self.cwd = cwd
        self.entrypoint = entrypoint
        self.activity = activity
        self.activitySince = now
    }

    /// Last path component of the working directory.
    public var project: String {
        let last = URL(fileURLWithPath: cwd).lastPathComponent
        return last.isEmpty ? cwd : last
    }

    /// Desk name plate text (PRD FR-18: max 14 characters).
    public var plateLabel: String {
        name.count <= 14 ? name : String(name.prefix(13)) + "…"
    }

    public var isLeaving: Bool { activity == .leaving }

    /// A `claude --bg` session: no terminal or app to focus, closable with `claude stop`.
    public var isBackground: Bool { kind == "background" }

    /// Where the session runs, for cards: "Terminal", "Desktop app" or "Background".
    public var hostLabel: String { isBackground ? "Background" : entrypoint.displayName }

    /// Whether Claude Code runs the status line for this session, the only source of plan limits
    /// (FR-14). Only interactive terminal sessions do: the desktop app never ran it in a live check
    /// (2026-11-28), and background sessions have no screen to draw it on.
    public var runsStatusLine: Bool { entrypoint == .cli && !isBackground }

    /// Working now, or in any other state (idle, waiting on you, a PR or a rate limit) for less than
    /// `window`. A terminal session idle for days won't reply soon, so it no longer counts as bringing
    /// plan limits; and a permission prompt left overnight doesn't keep plan-limit checks going (FR-14).
    public func isActive(within window: TimeInterval, now: Date) -> Bool {
        switch activity {
        case .leaving: return false
        case .arriving, .thinking, .coding, .running, .reading, .delegating, .compacting: return true
        default: return now.timeIntervalSince(idleStartedAt ?? activitySince) < window
        }
    }
}
