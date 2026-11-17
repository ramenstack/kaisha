import Foundation

/// The freshest plan-limit reading from a status line (PRD §11 `UsageSnapshot`, FR-14).
public struct PlanLimits: Codable, Sendable, Equatable {
    public var rootId: String
    public var capturedAt: Date
    public var fiveHour: StatusLineSnapshot.Limit?
    public var sevenDay: StatusLineSnapshot.Limit?

    public init(
        rootId: String, capturedAt: Date, fiveHour: StatusLineSnapshot.Limit?, sevenDay: StatusLineSnapshot.Limit?
    ) {
        self.rootId = rootId
        self.capturedAt = capturedAt
        self.fiveHour = fiveHour
        self.sevenDay = sevenDay
    }

    /// Older than 15 min → shown "as of" (FR-14).
    public func isStale(now: Date) -> Bool { now.timeIntervalSince(capturedAt) > 15 * 60 }

    /// When the binding limit resets, if one is exhausted.
    public var exhaustedResetsAt: Date? {
        if let five = fiveHour, five.usedPercentage >= 100 { return five.resetsAt }
        if let week = sevenDay, week.usedPercentage >= 100 { return week.resetsAt }
        return nil
    }
}

/// Latest limits per root, persisted (`limits.json`, 0600) so the time card survives relaunch.
public struct PlanLimitsStore: Sendable {
    public let fileURL: URL

    public init(appSupport: URL) {
        fileURL = appSupport.appending(path: "limits.json", directoryHint: .notDirectory)
    }

    public func load() -> [String: PlanLimits] {
        guard let data = try? Data(contentsOf: fileURL) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([String: PlanLimits].self, from: data)) ?? [:]
    }

    public func save(_ limits: [String: PlanLimits]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(limits) else { return }
        try? SecureFile.write(data, to: fileURL)
    }
}
