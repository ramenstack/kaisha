import Foundation

/// Health of each data source, shown in Diagnostics and used for empty-state hints.
public struct SourceHealth: Sendable, Equatable {
    public var registryLastScan: Date?
    /// Labels of Claude roots whose directory does not exist.
    public var missingRoots: [String] = []
    public var agentsLastSuccess: Date?
    public var agentsLastError: String?
    public var claudeCLIPath: String?
    public var transcriptsLastRead: Date?
    /// Unread transcript bytes (non-zero while the first usage scan catches up).
    public var transcriptBacklogBytes: UInt64 = 0
    /// Enhanced Mode ingest.
    public var ingestListening = false
    public var ingestError: String?
    public var hooksLastEvent: Date?
    public var statusLineLastEvent: Date?
    public var ingestInvalidFrames = 0
    /// GitHub CLI availability for PR features (FR-13).
    public var github: PRWatcher.Health = .notChecked
    /// Plan-limit checks (ADR-0007): on or off, running, and the last failure.
    public var limitsCheck = LimitsCheckStatus()

    public init() {}
}

/// Everything the menu bar, panel and widget render at one instant.
public struct OfficeSnapshot: Sendable, Equatable {
    /// Sessions with a desk, by desk index.
    public var seated: [SessionState]
    /// Sessions without a free desk ("in the break room").
    public var overflow: [SessionState]
    /// Sessions quiet long enough to leave their desks (FR-32), longest-quiet first.
    public var waitingRoom: [SessionState]
    /// Sessions removed after their time in the waiting room; not listed anywhere (FR-32).
    public var removedFromWaitingRoom: Int
    public var needsYouCount: Int
    public var health: SourceHealth
    public var usage: UsageSummary
    /// Freshest plan limits (default root first), from the status line or a limit check.
    public var limits: PlanLimits?
    public var generatedAt: Date

    public init(
        seated: [SessionState], overflow: [SessionState], waitingRoom: [SessionState] = [],
        removedFromWaitingRoom: Int = 0, needsYouCount: Int, health: SourceHealth, usage: UsageSummary = .empty,
        limits: PlanLimits? = nil, generatedAt: Date
    ) {
        self.seated = seated
        self.overflow = overflow
        self.waitingRoom = waitingRoom
        self.removedFromWaitingRoom = removedFromWaitingRoom
        self.needsYouCount = needsYouCount
        self.health = health
        self.usage = usage
        self.limits = limits
        self.generatedAt = generatedAt
    }

    public static let empty = OfficeSnapshot(
        seated: [], overflow: [], needsYouCount: 0, health: SourceHealth(), generatedAt: .distantPast)

    /// Sessions in the office (at a desk or in the break room): needs-you first, then by desk.
    public var atWork: [SessionState] {
        (seated + overflow).sorted { lhs, rhs in
            if lhs.activity.needsYou != rhs.activity.needsYou { return lhs.activity.needsYou }
            return (lhs.deskIndex ?? Int.max, lhs.id) < (rhs.deskIndex ?? Int.max, rhs.id)
        }
    }

    /// Every live session: those at work, then the waiting room.
    public var allSessions: [SessionState] { atWork + waitingRoom }

    /// No live sessions at all (the waiting room counts).
    public var isEmpty: Bool { seated.isEmpty && overflow.isEmpty && waitingRoom.isEmpty }
}
