import Foundation

/// The freshest plan-limit reading (PRD §11 `UsageSnapshot`, FR-14): from a terminal session's status
/// line, or from Kaisha's own limit check (ADR-0007).
public struct PlanLimits: Codable, Sendable, Equatable {
    /// Where a reading came from.
    public enum Source: String, Codable, Sendable {
        /// A status line frame (Enhanced Mode), sent by terminal sessions as they reply.
        case statusLine
        /// A small headless `claude -p` request's `rate_limit_event` (`PlanLimitsChecker`).
        case check
    }

    public var rootId: String
    public var capturedAt: Date
    public var fiveHour: StatusLineSnapshot.Limit?
    public var sevenDay: StatusLineSnapshot.Limit?
    public var source: Source

    public init(
        rootId: String, capturedAt: Date, fiveHour: StatusLineSnapshot.Limit?, sevenDay: StatusLineSnapshot.Limit?,
        source: Source = .statusLine
    ) {
        self.rootId = rootId
        self.capturedAt = capturedAt
        self.fiveHour = fiveHour
        self.sevenDay = sevenDay
        self.source = source
    }

    private enum CodingKeys: String, CodingKey { case rootId, capturedAt, fiveHour, sevenDay, source }

    /// Readings saved before limit checks existed have no `source`: they came from the status line.
    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        rootId = try container.decode(String.self, forKey: .rootId)
        capturedAt = try container.decode(Date.self, forKey: .capturedAt)
        fiveHour = try container.decodeIfPresent(StatusLineSnapshot.Limit.self, forKey: .fiveHour)
        sevenDay = try container.decodeIfPresent(StatusLineSnapshot.Limit.self, forKey: .sevenDay)
        source = try container.decodeIfPresent(Source.self, forKey: .source) ?? .statusLine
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
