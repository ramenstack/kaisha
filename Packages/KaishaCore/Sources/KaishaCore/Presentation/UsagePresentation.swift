import Foundation

/// Everything the time card shows (FR-14): plan-limit bars with reset countdowns, or why there are none.
public struct TimeCard: Sendable, Equatable {
    public enum Level: Sendable, Equatable { case normal, warning, critical }

    public struct Bar: Sendable, Equatable {
        public var title: String
        /// 0…1; nil once the window has reset and no newer reading arrived.
        public var fraction: Double?
        public var percentText: String
        public var resetText: String?
        public var level: Level
    }

    public enum State: Sendable, Equatable {
        case available
        /// Nothing brings limits: checks are off and no terminal session was active in the last hour.
        /// The card offers to turn checks on, and Enhanced Mode when it's off (status lines need it).
        case noSource(enhancedModeOn: Bool)
        /// Checks are off, Enhanced Mode is on and a terminal session was active in the last hour: its
        /// next reply's status line brings limits (Pro, Max and Ultra plans only).
        case waitingForData
        /// Checks are on and the first one is running.
        case checking
        /// Checks are on but none has run yet: they run while a session works, or when the menu opens.
        case waitingForCheck
        /// Checks are on and the last one failed (its reason).
        case checkFailed(String)
    }

    public var state: State
    public var bars: [Bar]
    /// "as of 14:05" when the reading is older than 15 min.
    public var asOf: String?
    /// Under the bars when the reading came from a limit check ("Checked 14:51"), or while one runs.
    public var footnote: String?

    /// `terminalSessionOpen`: a session that runs the status line (`SessionState.runsStatusLine`) was
    /// active in the last hour. `check`: plan-limit checks (ADR-0007).
    public static func make(
        limits: PlanLimits?, enhancedModeOn: Bool, terminalSessionOpen: Bool = true,
        check: LimitsCheckStatus = LimitsCheckStatus(), now: Date, calendar: Calendar = .current,
        locale: Locale = .current
    ) -> TimeCard {
        let empty = emptyState(enhancedModeOn: enhancedModeOn, terminalSessionOpen: terminalSessionOpen, check: check)
        guard let limits else { return TimeCard(state: empty, bars: [], asOf: nil) }
        var bars: [Bar] = []
        if let five = limits.fiveHour { bars.append(bar("5-hour", five, now: now, calendar: calendar, locale: locale)) }
        if let week = limits.sevenDay { bars.append(bar("Weekly", week, now: now, calendar: calendar, locale: locale)) }
        guard !bars.isEmpty else { return TimeCard(state: empty, bars: [], asOf: nil) }
        let stale = limits.isStale(now: now)
        let asOf = stale ? "as of " + clock(limits.capturedAt, calendar: calendar, locale: locale) : nil
        var footnote: String?
        if check.running {
            footnote = "Checking plan limits…"
        } else if limits.source == .check {
            footnote =
                stale ? "From a limit check" : "Checked " + clock(limits.capturedAt, calendar: calendar, locale: locale)
        }
        return TimeCard(state: .available, bars: bars, asOf: asOf, footnote: footnote)
    }

    static func emptyState(enhancedModeOn: Bool, terminalSessionOpen: Bool, check: LimitsCheckStatus) -> State {
        if check.enabled {
            if check.running { return .checking }
            if let error = check.lastError { return .checkFailed(error) }
            return .waitingForCheck
        }
        return enhancedModeOn && terminalSessionOpen ? .waitingForData : .noSource(enhancedModeOn: enhancedModeOn)
    }

    static func bar(
        _ title: String, _ limit: StatusLineSnapshot.Limit, now: Date, calendar: Calendar, locale: Locale
    ) -> Bar {
        if let resets = limit.resetsAt, resets <= now {
            return Bar(title: title, fraction: nil, percentText: "—", resetText: "reset", level: .normal)
        }
        let used = min(100, max(0, limit.usedPercentage))
        let level: Level = used >= 95 ? .critical : used >= 80 ? .warning : .normal
        return Bar(
            title: title, fraction: used / 100, percentText: "\(Int(used.rounded()))%",
            resetText: limit.resetsAt.map { countdown(to: $0, now: now, calendar: calendar, locale: locale) },
            level: level)
    }

    /// "resets in 42 min", "resets in 3h 12m", or "resets Thu 09:00".
    static func countdown(to date: Date, now: Date, calendar: Calendar, locale: Locale) -> String {
        let seconds = Int(date.timeIntervalSince(now))
        if seconds < 3600 { return "resets in \(max(1, seconds / 60)) min" }
        if seconds < 24 * 3600 { return "resets in \(seconds / 3600)h \((seconds % 3600) / 60)m" }
        var style = Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: calendar)
            .weekday(.abbreviated)
        style.timeZone = calendar.timeZone
        return "resets \(date.formatted(style)) \(clock(date, calendar: calendar, locale: locale))"
    }

    /// The user's own short time style (12- or 24-hour per locale).
    static func clock(_ date: Date, calendar: Calendar, locale: Locale) -> String {
        date.formatted(
            Date.FormatStyle(
                date: .omitted, time: .shortened, locale: locale, calendar: calendar, timeZone: calendar.timeZone))
    }
}

/// Everything the expense slip shows (FR-15): tokens and API-equivalent cost.
public struct ExpenseSlip: Sendable, Equatable {
    public struct Line: Sendable, Equatable {
        public var title: String
        public var cost: String
        public var tokens: String
    }

    public var today: Line
    public var week: Line
    /// Top models by 7-day cost.
    public var models: [Line]
    /// Live sessions by cost.
    public var sessions: [Line]
    /// Always says it's an estimate; adds "still counting" / unpriced notes.
    public var note: String

    public static func make(
        usage: UsageSummary, sessions: [SessionState], maxModels: Int = 4, maxSessions: Int = 6
    )
        -> ExpenseSlip
    {
        let models = usage.byModel.prefix(maxModels).map {
            Line(title: modelName($0.model), cost: money($0.totals.costUSD), tokens: tokens($0.totals.tokens.total))
        }
        let sessionLines =
            sessions
            .compactMap { session in session.usage.map { (session, $0) } }
            .sorted { $0.1.displayCostUSD > $1.1.displayCostUSD }
            .prefix(maxSessions)
            .map { session, usage in
                Line(title: session.name, cost: money(usage.displayCostUSD), tokens: tokens(usage.totals.tokens.total))
            }
        var notes = ["API-equivalent estimate"]
        if !usage.isComplete { notes.append("still counting recent transcripts") }
        if usage.last7Days.unpricedTokens > 0 {
            notes.append("\(tokens(usage.last7Days.unpricedTokens)) tokens from unpriced models")
        }
        return ExpenseSlip(
            today: Line(title: "Today", cost: money(usage.today.costUSD), tokens: tokens(usage.today.tokens.total)),
            week: Line(
                title: "7 days", cost: money(usage.last7Days.costUSD), tokens: tokens(usage.last7Days.tokens.total)),
            models: Array(models), sessions: Array(sessionLines), note: notes.joined(separator: " · "))
    }

    /// `$195.48`; tiny non-zero amounts show as `<$0.01`.
    public static func money(_ value: Decimal) -> String {
        if value > 0, value < Decimal(string: "0.01") ?? 0 { return "<$0.01" }
        var rounded = Decimal()
        var input = value
        NSDecimalRound(&rounded, &input, 2, .plain)
        return rounded.formatted(.currency(code: "USD").locale(Locale(identifier: "en_US")))
    }

    /// 950 → "950", 12_400 → "12.4K", 304_355_484 → "304M", 1_200_000_000 → "1.2B".
    public static func tokens(_ value: Int64) -> String {
        let number = Double(value)
        func scaled(_ divisor: Double, _ suffix: String) -> String {
            let amount = number / divisor
            return (amount >= 100 ? String(format: "%.0f", amount) : String(format: "%.1f", amount))
                .replacingOccurrences(of: ".0", with: "") + suffix
        }
        switch value {
        case ..<1000: return "\(value)"
        case ..<1_000_000: return scaled(1000, "K")
        case ..<1_000_000_000: return scaled(1_000_000, "M")
        default: return scaled(1_000_000_000, "B")
        }
    }

    /// `claude-opus-5-5` → "Opus 5.5", `claude-haiku-4-5-20251001` → "Haiku 4.5".
    public static func modelName(_ id: String) -> String {
        var parts = PriceTable.normalize(id).split(separator: "-").map(String.init)
        if parts.first == "claude" { parts.removeFirst() }
        if let last = parts.last, last.count == 8, last.allSatisfy(\.isNumber) { parts.removeLast() }
        guard let family = parts.first, !family.isEmpty else { return id }
        let version = parts.dropFirst().joined(separator: ".")
        return family.prefix(1).uppercased() + family.dropFirst() + (version.isEmpty ? "" : " \(version)")
    }
}
