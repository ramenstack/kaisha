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
    public internal(set) var tmux: String?
    public internal(set) var startedAt: Date?
    public internal(set) var activity: Activity
    public internal(set) var activitySince: Date
    public internal(set) var waitingFor: String?
    /// Desk 0 is nearest the bucho's desk; `nil` means overflow ("in the break room").
    public internal(set) var deskIndex: Int?
    /// From the transcript (FR-3).
    public internal(set) var gitBranch: String?
    public internal(set) var model: String?
    /// Tokens and estimated cost (FR-15); filled in by the pipeline.
    public internal(set) var usage: SessionUsage?

    // Source signals (module-internal bookkeeping for the reducer).
    var registryActivity: Activity?
    var registryStatus: RegistryEntry.Status?
    var agentsActivity: Activity?
    var agentsAt: Date?
    var inRegistry = false
    var inAgents = false
    var transcriptActivity: Activity?
    var transcriptAt: Date?
    var transient: Activity?
    var transientUntil: Date?
    var idleSince: Date?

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
}
