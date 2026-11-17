import Foundation

/// The minimal, versioned payload the sandboxed widget reads from the App Group container
/// (PRD §11 `WidgetSnapshot`). Labels and states only — never paths or tool targets.
public struct WidgetSnapshot: Codable, Sendable, Equatable {
    public struct Desk: Codable, Sendable, Equatable {
        /// Desk index, or -1 for a session in the break room (no free desk).
        public var deskIndex: Int
        public var label: String
        public var activityCode: String
        public var since: Date
        /// Human-readable activity, e.g. "Has a question for you". Optional for older snapshots.
        public var activityLabel: String?
        /// Whether this session needs the user. Optional for older snapshots.
        public var needsYou: Bool?
        /// For `kaisha://focus?session=<id>` when the desk is tapped. Optional for older snapshots.
        public var sessionId: String?

        public init(
            deskIndex: Int, label: String, activityCode: String, since: Date, activityLabel: String? = nil,
            needsYou: Bool? = nil, sessionId: String? = nil
        ) {
            self.deskIndex = deskIndex
            self.label = label
            self.activityCode = activityCode
            self.since = since
            self.activityLabel = activityLabel
            self.needsYou = needsYou
            self.sessionId = sessionId
        }
    }

    /// Plan limits and today's cost for the medium/large widgets (PRD §11). No paths, no targets.
    public struct Usage: Codable, Sendable, Equatable {
        public var fiveHourPct: Double?
        public var fiveHourResetsAt: Date?
        public var sevenDayPct: Double?
        public var sevenDayResetsAt: Date?
        public var limitsCapturedAt: Date?
        public var todayCostUSD: Decimal?
        public var todayTokens: Int64?

        public init(
            fiveHourPct: Double? = nil, fiveHourResetsAt: Date? = nil, sevenDayPct: Double? = nil,
            sevenDayResetsAt: Date? = nil, limitsCapturedAt: Date? = nil, todayCostUSD: Decimal? = nil,
            todayTokens: Int64? = nil
        ) {
            self.fiveHourPct = fiveHourPct
            self.fiveHourResetsAt = fiveHourResetsAt
            self.sevenDayPct = sevenDayPct
            self.sevenDayResetsAt = sevenDayResetsAt
            self.limitsCapturedAt = limitsCapturedAt
            self.todayCostUSD = todayCostUSD
            self.todayTokens = todayTokens
        }
    }

    public var schema: Int
    public var generatedAt: Date
    public var needsYou: Int
    /// Needs-you sessions first, then by desk — the widget shows the top rows.
    public var desks: [Desk]
    /// Optional for older snapshots.
    public var usage: Usage?

    public static let fileName = "snapshot.json"

    public init(schema: Int = 1, generatedAt: Date, needsYou: Int, desks: [Desk], usage: Usage? = nil) {
        self.schema = schema
        self.generatedAt = generatedAt
        self.needsYou = needsYou
        self.desks = desks
        self.usage = usage
    }

    public init(office: OfficeSnapshot) {
        self.init(
            generatedAt: office.generatedAt,
            needsYou: office.needsYouCount,
            desks: office.allSessions.map { session in
                Desk(
                    deskIndex: session.deskIndex ?? -1, label: session.plateLabel,
                    activityCode: session.activity.code, since: session.activitySince,
                    activityLabel: session.activity.genericLabel, needsYou: session.activity.needsYou,
                    sessionId: session.id)
            },
            usage: Usage(
                fiveHourPct: office.limits?.fiveHour?.usedPercentage,
                fiveHourResetsAt: office.limits?.fiveHour?.resetsAt,
                sevenDayPct: office.limits?.sevenDay?.usedPercentage,
                sevenDayResetsAt: office.limits?.sevenDay?.resetsAt, limitsCapturedAt: office.limits?.capturedAt,
                todayCostUSD: office.usage.today.costUSD, todayTokens: office.usage.today.tokens.total))
    }

    public func encoded() throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(self)
    }

    public static func decode(_ data: Data) -> WidgetSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let snapshot = try? decoder.decode(WidgetSnapshot.self, from: data), snapshot.schema == 1 else {
            return nil
        }
        return snapshot
    }
}
