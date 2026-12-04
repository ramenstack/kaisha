import Foundation

/// Everything the time card shows (FR-14): plan-limit bars with when each resets and how long until
/// then, or why there are none.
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
    /// Under the bars when the reading came from a limit check ("Checked 14:51"), or while one runs; after
    /// a refresh that came too soon, when the next check may run ("next check after 15:06"), also under
    /// an empty card's note.
    public var footnote: String?
    /// A limit check is running: the refresh button waits for it.
    public var isChecking = false

    /// `terminalSessionOpen`: a session that runs the status line (`SessionState.runsStatusLine`) was
    /// active in the last hour. `check`: plan-limit checks (ADR-0007).
    public static func make(
        limits: PlanLimits?, enhancedModeOn: Bool, terminalSessionOpen: Bool = true,
        check: LimitsCheckStatus = LimitsCheckStatus(), now: Date, calendar: Calendar = .current,
        locale: Locale = .current
    ) -> TimeCard {
        let empty = emptyState(enhancedModeOn: enhancedModeOn, terminalSessionOpen: terminalSessionOpen, check: check)
        // After a refresh that came too soon, until then (a check clears it when it starts).
        let next = check.nextCheckAt.flatMap { $0 > now && !check.running ? $0 : nil }
            .map { clock($0, calendar: calendar, locale: locale) }
        let emptyCard = TimeCard(
            state: empty, bars: [], asOf: nil, footnote: next.map { "Next limit check after " + $0 },
            isChecking: check.running)
        guard let limits else { return emptyCard }
        var bars: [Bar] = []
        if let five = limits.fiveHour { bars.append(bar("5-hour", five, now: now, calendar: calendar, locale: locale)) }
        if let week = limits.sevenDay { bars.append(bar("Weekly", week, now: now, calendar: calendar, locale: locale)) }
        guard !bars.isEmpty else { return emptyCard }
        let stale = limits.isStale(now: now)
        let asOf = stale ? "as of " + clock(limits.capturedAt, calendar: calendar, locale: locale) : nil
        var footnote: String?
        if check.running {
            footnote = "Checking plan limits…"
        } else if limits.source == .check {
            footnote =
                stale ? "From a limit check" : "Checked " + clock(limits.capturedAt, calendar: calendar, locale: locale)
        }
        if let next {
            footnote = footnote.map { "\($0) · next check after \(next)" } ?? "Next limit check after " + next
        }
        return TimeCard(state: .available, bars: bars, asOf: asOf, footnote: footnote, isChecking: check.running)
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

    /// When the window resets and how long until then: "resets 19:40 · in 2h 14m",
    /// "resets Thu 17:26 · in 3d 0h 0m".
    static func countdown(to date: Date, now: Date, calendar: Calendar, locale: Locale) -> String {
        let reset = reset(at: date, now: now, calendar: calendar, locale: locale)
        return "resets \(reset.when) · in \(reset.within)"
    }

    /// `when`: the clock time alone today, with the weekday later this week, with the date a week or
    /// more away ("19:40", "Thu 17:26", "9 Dec 10:00", in the user's own time style). `within`: the
    /// time left in days, hours and minutes (`duration(seconds:)`).
    static func reset(at date: Date, now: Date, calendar: Calendar, locale: Locale) -> (when: String, within: String) {
        let interval = date.timeIntervalSince(now)
        let seconds = interval.isFinite ? Int(max(-1e9, min(1e9, interval))) : 0
        let time = clock(date, calendar: calendar, locale: locale)
        let days =
            calendar.dateComponents([.day], from: calendar.startOfDay(for: now), to: calendar.startOfDay(for: date))
            .day ?? 0
        guard days != 0 else { return (time, duration(seconds: seconds)) }
        var style = Date.FormatStyle(date: .omitted, time: .omitted, locale: locale, calendar: calendar)
        style = (1..<7).contains(days) ? style.weekday(.abbreviated) : style.day().month(.abbreviated)
        style.timeZone = calendar.timeZone
        return ("\(date.formatted(style)) \(time)", duration(seconds: seconds))
    }

    /// "42m", "2h 14m", "1d 5h 30m"; whole minutes, rounded down, and at least one.
    static func duration(seconds: Int) -> String {
        let minutes = max(1, seconds / 60)
        let (days, hours, rest) = (minutes / 1440, (minutes % 1440) / 60, minutes % 60)
        if days > 0 { return "\(days)d \(hours)h \(rest)m" }
        if hours > 0 { return "\(hours)h \(rest)m" }
        return "\(rest)m"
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
    public struct Line: Sendable, Equatable, Identifiable {
        /// Unique within its list: the model id for a model line, the session id for a session line.
        /// Titles can repeat (two sessions with one name), so lists key on this.
        public var id: String
        public var title: String
        public var cost: String
        public var tokens: String

        public init(id: String? = nil, title: String, cost: String, tokens: String) {
            self.id = id ?? title
            self.title = title
            self.cost = cost
            self.tokens = tokens
        }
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
            Line(
                id: $0.model, title: modelName($0.model), cost: money($0.totals.costUSD),
                tokens: tokens($0.totals.tokens.total))
        }
        let sessionLines =
            sessions
            .compactMap { session in session.usage.map { (session, $0) } }
            .sorted { lhs, rhs in
                let (left, right) = (lhs.1, rhs.1)
                if left.displayCostUSD != right.displayCostUSD { return left.displayCostUSD > right.displayCostUSD }
                if left.totals.tokens.total != right.totals.tokens.total {
                    return left.totals.tokens.total > right.totals.tokens.total
                }
                return (lhs.0.name, lhs.0.id) < (rhs.0.name, rhs.0.id)
            }
            .prefix(maxSessions)
            .map { session, usage in
                Line(
                    id: session.id, title: session.name, cost: money(usage.displayCostUSD),
                    tokens: tokens(usage.totals.tokens.total))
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

    /// `$123.45`; tiny non-zero amounts show as `<$0.01`.
    public static func money(_ value: Decimal) -> String {
        if value > 0, value < Decimal(string: "0.01") ?? 0 { return "<$0.01" }
        var rounded = Decimal()
        var input = value
        NSDecimalRound(&rounded, &input, 2, .plain)
        return rounded.formatted(.currency(code: "USD").locale(Locale(identifier: "en_US")))
    }

    /// 950 → "950", 12_400 → "12.4K", 312_345_678 → "312M", 1_200_000_000 → "1.2B". A value that
    /// rounds up to 1000 of one unit moves to the next: 999_950 → "1M", not "1000K".
    public static func tokens(_ value: Int64) -> String {
        guard value >= 1000 else { return "\(value)" }
        let units: [(divisor: Double, suffix: String)] = [(1e3, "K"), (1e6, "M"), (1e9, "B")]
        func scaled(_ index: Int) -> String {
            let amount = Double(value) / units[index].divisor
            return (amount >= 100 ? String(format: "%.0f", amount) : String(format: "%.1f", amount))
                .replacingOccurrences(of: ".0", with: "")
        }
        var index = value < 1_000_000 ? 0 : value < 1_000_000_000 ? 1 : 2
        var text = scaled(index)
        if text == "1000", index < units.count - 1 {
            index += 1
            text = scaled(index)
        }
        return text + units[index].suffix
    }

    /// `claude-opus-5-5` → "Opus 5.5", `claude-haiku-4-5-20251001` → "Haiku 4.5", and old-style ids,
    /// version first: `claude-3-5-sonnet-20241022` → "Sonnet 3.5".
    public static func modelName(_ id: String) -> String {
        func isVersion(_ part: String) -> Bool {
            !part.isEmpty && part.allSatisfy { $0.isASCII && ($0.isNumber || $0 == ".") }
        }
        var parts = PriceTable.canonicalId(id).split(separator: "-").map(String.init)
        if parts.first == "claude" { parts.removeFirst() }
        // Old style puts the version before the family (`3-5-sonnet`); current style after (`opus-5-5`).
        var version = Array(parts.prefix(while: isVersion))
        parts.removeFirst(version.count)
        guard let family = parts.first, !family.isEmpty else {
            return version.isEmpty ? id : "Claude " + version.joined(separator: ".")
        }
        parts.removeFirst()
        if version.isEmpty {
            version = Array(parts.prefix(while: isVersion))
            parts.removeFirst(version.count)
        }
        let words =
            [family.prefix(1).uppercased() + family.dropFirst()]
            + (version.isEmpty ? [] : [version.joined(separator: ".")]) + parts
        return words.joined(separator: " ")
    }
}
