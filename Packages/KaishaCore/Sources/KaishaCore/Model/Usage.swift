import Foundation

/// Token counts for one or more API requests (PRD §11 `DailyUsage`). Cache writes are split by TTL
/// because the agent CLI uses both, and they are priced differently.
public struct TokenCounts: Codable, Sendable, Equatable, Hashable {
    public var input: Int64
    public var output: Int64
    public var cacheWrite5m: Int64
    public var cacheWrite1h: Int64
    public var cacheRead: Int64

    public init(
        input: Int64 = 0, output: Int64 = 0, cacheWrite5m: Int64 = 0, cacheWrite1h: Int64 = 0, cacheRead: Int64 = 0
    ) {
        self.input = input
        self.output = output
        self.cacheWrite5m = cacheWrite5m
        self.cacheWrite1h = cacheWrite1h
        self.cacheRead = cacheRead
    }

    public static let zero = TokenCounts()

    // Sums saturate instead of trapping: parsing caps each response's counts, but totals loaded from
    // `usage.json` are not capped, and a trap here would repeat on every launch.
    public var cacheWrite: Int64 { cacheWrite5m.saturatingAdd(cacheWrite1h) }
    public var total: Int64 { input.saturatingAdd(output).saturatingAdd(cacheWrite).saturatingAdd(cacheRead) }
    public var isZero: Bool { total == 0 }

    public static func + (lhs: TokenCounts, rhs: TokenCounts) -> TokenCounts {
        TokenCounts(
            input: lhs.input.saturatingAdd(rhs.input), output: lhs.output.saturatingAdd(rhs.output),
            cacheWrite5m: lhs.cacheWrite5m.saturatingAdd(rhs.cacheWrite5m),
            cacheWrite1h: lhs.cacheWrite1h.saturatingAdd(rhs.cacheWrite1h),
            cacheRead: lhs.cacheRead.saturatingAdd(rhs.cacheRead))
    }

    public static func += (lhs: inout TokenCounts, rhs: TokenCounts) { lhs = lhs + rhs }
}

/// One deduplicated assistant response's usage, extracted from a transcript line.
public struct UsageDelta: Sendable, Equatable {
    public var rootId: String
    public var sessionId: String
    /// `message.id` + `requestId` — the dedup key.
    public var messageKey: String
    public var model: String
    public var at: Date
    /// Subagent (sidechain) traffic still costs tokens; it counts toward totals.
    public var isSidechain: Bool
    public var isFast: Bool
    public var tokens: TokenCounts

    public init(
        rootId: String, sessionId: String, messageKey: String, model: String, at: Date, isSidechain: Bool,
        isFast: Bool, tokens: TokenCounts
    ) {
        self.rootId = rootId
        self.sessionId = sessionId
        self.messageKey = messageKey
        self.model = model
        self.at = at
        self.isSidechain = isSidechain
        self.isFast = isFast
        self.tokens = tokens
    }
}

/// Tokens and estimated cost, optionally broken down per model.
public struct UsageTotals: Codable, Sendable, Equatable {
    public var tokens: TokenCounts
    /// API-equivalent estimate in USD; covers only priced models.
    public var costUSD: Decimal
    /// Tokens from models missing from the price table (shown, but not costed).
    public var unpricedTokens: Int64

    public init(tokens: TokenCounts = .zero, costUSD: Decimal = 0, unpricedTokens: Int64 = 0) {
        self.tokens = tokens
        self.costUSD = costUSD
        self.unpricedTokens = unpricedTokens
    }

    public static let zero = UsageTotals()

    public mutating func add(_ tokens: TokenCounts, cost: Decimal?) {
        self.tokens += tokens
        if let cost { costUSD += cost } else { unpricedTokens = unpricedTokens.saturatingAdd(tokens.total) }
    }

    public mutating func add(_ other: UsageTotals) {
        tokens += other.tokens
        costUSD += other.costUSD
        unpricedTokens = unpricedTokens.saturatingAdd(other.unpricedTokens)
    }
}

extension Int64 {
    /// `self + other`, pinned to `Int64.max` (or `.min`) instead of trapping on overflow.
    func saturatingAdd(_ other: Int64) -> Int64 {
        let (sum, overflow) = addingReportingOverflow(other)
        return overflow ? (other > 0 ? .max : .min) : sum
    }
}

/// Per-session usage. `statusLineCostUSD` (Enhanced Mode) wins over the transcript estimate (FR-15).
public struct SessionUsage: Codable, Sendable, Equatable {
    public var totals: UsageTotals
    public var lastModel: String?
    public var lastSeenAt: Date
    public var statusLineCostUSD: Decimal?

    public init(
        totals: UsageTotals = .zero, lastModel: String? = nil, lastSeenAt: Date, statusLineCostUSD: Decimal? = nil
    ) {
        self.totals = totals
        self.lastModel = lastModel
        self.lastSeenAt = lastSeenAt
        self.statusLineCostUSD = statusLineCostUSD
    }

    /// The cost to display for this session.
    public var displayCostUSD: Decimal { statusLineCostUSD ?? totals.costUSD }
}

/// What the usage UI renders (FR-15): today, last 7 days, per model and per session.
public struct UsageSummary: Sendable, Equatable {
    public var today: UsageTotals
    public var last7Days: UsageTotals
    /// Last-7-day totals per model (`PriceTable.canonicalId`), largest cost first, then most tokens,
    /// then by id.
    public var byModel: [ModelUsage]
    /// Per-session usage keyed by session id.
    public var bySession: [String: SessionUsage]
    /// False while the first transcript scan is still catching up.
    public var isComplete: Bool

    public struct ModelUsage: Sendable, Equatable {
        public var model: String
        public var totals: UsageTotals
    }

    public init(
        today: UsageTotals = .zero, last7Days: UsageTotals = .zero, byModel: [ModelUsage] = [],
        bySession: [String: SessionUsage] = [:], isComplete: Bool = false
    ) {
        self.today = today
        self.last7Days = last7Days
        self.byModel = byModel
        self.bySession = bySession
        self.isComplete = isComplete
    }

    public static let empty = UsageSummary()
}
