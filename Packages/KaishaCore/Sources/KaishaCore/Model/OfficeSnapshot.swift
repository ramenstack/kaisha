import Foundation

/// Health of each data source, shown in Diagnostics and used for empty-state hints.
public struct SourceHealth: Sendable, Equatable {
    public var registryLastScan: Date?
    /// Labels of Claude roots whose directory does not exist.
    public var missingRoots: [String] = []
    public var agentsLastSuccess: Date?
    public var agentsLastError: String?
    public var claudeCLIPath: String?

    public init() {}
}

/// Everything the menu bar, panel and widget render at one instant.
public struct OfficeSnapshot: Sendable, Equatable {
    /// Sessions with a desk, by desk index.
    public var seated: [SessionState]
    /// Sessions without a free desk ("in the break room").
    public var overflow: [SessionState]
    public var needsYouCount: Int
    public var health: SourceHealth
    public var generatedAt: Date

    public init(
        seated: [SessionState], overflow: [SessionState], needsYouCount: Int, health: SourceHealth, generatedAt: Date
    ) {
        self.seated = seated
        self.overflow = overflow
        self.needsYouCount = needsYouCount
        self.health = health
        self.generatedAt = generatedAt
    }

    public static let empty = OfficeSnapshot(
        seated: [], overflow: [], needsYouCount: 0, health: SourceHealth(), generatedAt: .distantPast)

    /// All sessions, needs-you first, then by desk.
    public var allSessions: [SessionState] {
        (seated + overflow).sorted { lhs, rhs in
            if lhs.activity.needsYou != rhs.activity.needsYou { return lhs.activity.needsYou }
            return (lhs.deskIndex ?? Int.max, lhs.id) < (rhs.deskIndex ?? Int.max, rhs.id)
        }
    }

    public var isEmpty: Bool { seated.isEmpty && overflow.isEmpty }
}
