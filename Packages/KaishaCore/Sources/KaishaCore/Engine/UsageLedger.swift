import Foundation

/// Persisted usage totals: per (root, local day, model) and per session (PRD §11 `DailyUsage`).
/// Pure value type; `UsageEngine` owns one and persists it.
public struct UsageLedger: Sendable, Equatable {
    public struct DayKey: Hashable, Sendable, Codable {
        public var rootId: String
        /// Local calendar day, `YYYY-MM-DD`.
        public var date: String
        public var model: String
    }

    /// One session's usage on one local day (the daily office report).
    public struct SessionDayKey: Hashable, Sendable, Codable {
        public var sessionId: String
        public var date: String
    }

    public private(set) var days: [DayKey: UsageTotals] = [:]
    public private(set) var sessions: [String: SessionUsage] = [:]
    public private(set) var sessionDays: [SessionDayKey: UsageTotals] = [:]
    /// Set by a rescan (`resetWindow`): the days before this one (`YYYY-MM-DD`) were kept, so a response
    /// dated on them was already counted and only adds to its session's all-time total.
    public private(set) var keptBefore: String?

    public static let retentionDays = 400
    public static let sessionRetention: TimeInterval = 8 * 24 * 3600

    public init() {}

    /// Adds one deduplicated response's usage.
    public mutating func apply(_ delta: UsageDelta, prices: PriceTable, calendar: Calendar) {
        let cost = prices.cost(of: delta.tokens, model: delta.model, fast: delta.isFast)
        let key = DayKey(rootId: delta.rootId, date: Self.dayString(delta.at, calendar: calendar), model: delta.model)
        if keptBefore.map({ key.date >= $0 }) ?? true {
            days[key, default: .zero].add(delta.tokens, cost: cost)
            sessionDays[SessionDayKey(sessionId: delta.sessionId, date: key.date), default: .zero]
                .add(delta.tokens, cost: cost)
        }

        var session = sessions[delta.sessionId] ?? SessionUsage(lastSeenAt: delta.at)
        session.totals.add(delta.tokens, cost: cost)
        if !delta.isSidechain { session.lastModel = delta.model }
        session.lastSeenAt = max(session.lastSeenAt, delta.at)
        sessions[delta.sessionId] = session
    }

    /// Status line `cost.total_cost_usd` (Enhanced Mode) overrides the transcript estimate for a session.
    public mutating func setStatusLineCost(sessionId: String, usd: Decimal, at: Date) {
        guard usd >= 0, usd < 1_000_000 else { return }
        var session = sessions[sessionId] ?? SessionUsage(lastSeenAt: at)
        session.statusLineCostUSD = usd
        session.lastSeenAt = max(session.lastSeenAt, at)
        sessions[sessionId] = session
    }

    public func summary(now: Date, calendar: Calendar, isComplete: Bool) -> UsageSummary {
        let today = Self.dayString(now, calendar: calendar)
        let week = Set(
            (0..<7).compactMap { offset in
                calendar.date(byAdding: .day, value: -offset, to: now).map { Self.dayString($0, calendar: calendar) }
            })
        var summary = UsageSummary(bySession: sessions, isComplete: isComplete)
        var byModel: [String: UsageTotals] = [:]
        for (key, totals) in days where week.contains(key.date) {
            summary.last7Days.add(totals)
            // One line per model however the transcripts spell it (with or without a date, provider prefix).
            byModel[PriceTable.canonicalId(key.model), default: .zero].add(totals)
            if key.date == today { summary.today.add(totals) }
        }
        summary.byModel = byModel.map { UsageSummary.ModelUsage(model: $0.key, totals: $0.value) }
            .sorted { lhs, rhs in
                if lhs.totals.costUSD != rhs.totals.costUSD { return lhs.totals.costUSD > rhs.totals.costUSD }
                if lhs.totals.tokens.total != rhs.totals.tokens.total {
                    return lhs.totals.tokens.total > rhs.totals.tokens.total
                }
                return lhs.model < rhs.model
            }
        return summary
    }

    /// Each session's usage on one local day (`YYYY-MM-DD`), keyed by session id.
    public func sessionUsage(on date: String) -> [String: UsageTotals] {
        Dictionary(
            sessionDays.filter { $0.key.date == date }.map { ($0.key.sessionId, $0.value) },
            uniquingKeysWith: { lhs, _ in lhs })
    }

    /// Everything used on one local day, across roots and models.
    public func total(on date: String) -> UsageTotals {
        days.filter { $0.key.date == date }.values.reduce(into: UsageTotals.zero) { $0.add($1) }
    }

    /// Drops days past retention and sessions not seen recently.
    public mutating func prune(now: Date, calendar: Calendar) {
        if let oldest = calendar.date(byAdding: .day, value: -Self.retentionDays, to: now) {
            let cutoff = Self.dayString(oldest, calendar: calendar)
            days = days.filter { $0.key.date >= cutoff }
        }
        let sessionCutoff = Self.dayString(now.addingTimeInterval(-Self.sessionRetention), calendar: calendar)
        sessionDays = sessionDays.filter { $0.key.date >= sessionCutoff }
        sessions = sessions.filter { now.timeIntervalSince($0.value.lastSeenAt) <= Self.sessionRetention }
    }

    /// Forgets what a transcript rescan will recount (used when cursors were lost). The rescan reads
    /// every file modified since `start` from its first byte, so every day after `start`'s day is
    /// recounted in full: those days are cleared. `start`'s day and the days before it are kept, and
    /// from now on responses dated on them don't add to them again (`keptBefore`). Session totals are
    /// cleared and rebuilt from the rescan.
    public mutating func resetWindow(since start: Date, calendar: Calendar) {
        let firstRecounted = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: start)) ?? start
        let cutoff = Self.dayString(firstRecounted, calendar: calendar)
        days = days.filter { $0.key.date < cutoff }
        sessionDays = sessionDays.filter { $0.key.date < cutoff }
        sessions = [:]
        keptBefore = max(keptBefore ?? cutoff, cutoff)
    }

    public static func dayString(_ date: Date, calendar: Calendar) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        let year = parts.year ?? 0
        let month = parts.month ?? 0
        let day = parts.day ?? 0
        return String(format: "%04d-%02d-%02d", year, month, day)
    }
}

// MARK: - Persistence shape (`usage-ledger.json`)

extension UsageLedger: Codable {
    private struct DailyUsage: Codable {
        var rootId: String
        var date: String
        var model: String
        var totals: UsageTotals
    }

    private struct SessionDayUsage: Codable {
        var sessionId: String
        var date: String
        var totals: UsageTotals
    }

    private enum CodingKeys: String, CodingKey { case schema, days, sessions, sessionDays, keptBefore }

    public init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        guard try container.decode(Int.self, forKey: .schema) == 1 else {
            throw DecodingError.dataCorruptedError(forKey: .schema, in: container, debugDescription: "unknown schema")
        }
        let rows = try container.decode([DailyUsage].self, forKey: .days)
        days = Dictionary(
            rows.map { (DayKey(rootId: $0.rootId, date: $0.date, model: $0.model), $0.totals) },
            uniquingKeysWith: { lhs, rhs in
                var merged = lhs
                merged.add(rhs)
                return merged
            })
        sessions = try container.decode([String: SessionUsage].self, forKey: .sessions)
        // Added in Phase 1.1; older ledgers simply have no per-day session rows yet.
        let sessionRows = try container.decodeIfPresent([SessionDayUsage].self, forKey: .sessionDays) ?? []
        sessionDays = Dictionary(
            sessionRows.map { (SessionDayKey(sessionId: $0.sessionId, date: $0.date), $0.totals) },
            uniquingKeysWith: { lhs, rhs in
                var merged = lhs
                merged.add(rhs)
                return merged
            })
        keptBefore = try container.decodeIfPresent(String.self, forKey: .keptBefore)
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(1, forKey: .schema)
        let rows = days.map {
            DailyUsage(rootId: $0.key.rootId, date: $0.key.date, model: $0.key.model, totals: $0.value)
        }
        .sorted { ($0.date, $0.rootId, $0.model) < ($1.date, $1.rootId, $1.model) }
        try container.encode(rows, forKey: .days)
        try container.encode(sessions, forKey: .sessions)
        let sessionRows = sessionDays.map {
            SessionDayUsage(sessionId: $0.key.sessionId, date: $0.key.date, totals: $0.value)
        }
        .sorted { ($0.date, $0.sessionId) < ($1.date, $1.sessionId) }
        try container.encode(sessionRows, forKey: .sessionDays)
        try container.encodeIfPresent(keptBefore, forKey: .keptBefore)
    }
}
