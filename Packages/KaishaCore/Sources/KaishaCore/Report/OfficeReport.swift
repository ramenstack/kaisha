import Foundation

/// The daily office report (PRD §6.2 #9): per session, hours in each state (observed while
/// Kaisha ran), tokens and estimated cost for one local day — as CSV and Markdown.
/// Metadata only: names, projects, branches and numbers; never prompts, paths or tool targets.
public struct OfficeReport: Sendable, Equatable {
    public struct Row: Sendable, Equatable {
        public var sessionId: String
        public var name: String
        public var project: String
        public var branch: String?
        /// Nil when Kaisha never saw the session that day (its usage still counts).
        public var firstSeen: Date?
        public var lastSeen: Date?
        public var seconds: OfficeTimeLedger.Durations
        public var usage: UsageTotals
    }

    /// Local day, `YYYY-MM-DD`.
    public var date: String
    public var generatedAt: Date
    public var rows: [Row]
    /// The whole day's usage from the ledger (every session, every root).
    public var total: UsageTotals

    public init(
        date: String, generatedAt: Date, time: [String: OfficeTimeLedger.SessionDay],
        usage: [String: UsageTotals],
        total: UsageTotals
    ) {
        self.date = date
        self.generatedAt = generatedAt
        self.total = total
        var rows: [Row] = []
        for id in Set(time.keys).union(usage.keys) {
            let seen = time[id]
            rows.append(
                Row(
                    sessionId: id, name: seen?.name ?? "Not observed (\(id.prefix(8)))",
                    project: seen?.project ?? "",
                    branch: seen?.branch, firstSeen: seen?.firstSeen, lastSeen: seen?.lastSeen,
                    seconds: seen?.seconds ?? .init(), usage: usage[id] ?? .zero))
        }
        // Observed sessions in the order they showed up, then the rest by cost.
        self.rows = rows.sorted { lhs, rhs in
            switch (lhs.firstSeen, rhs.firstSeen) {
            case (let left?, let right?):
                (left, lhs.name, lhs.sessionId) < (right, rhs.name, rhs.sessionId)
            case (.some, nil): true
            case (nil, .some): false
            case (nil, nil):
                lhs.usage.costUSD != rhs.usage.costUSD
                    ? lhs.usage.costUSD > rhs.usage.costUSD : lhs.sessionId < rhs.sessionId
            }
        }
    }

    public var observedTime: OfficeTimeLedger.Durations {
        rows.reduce(into: OfficeTimeLedger.Durations()) { $0.add($1.seconds) }
    }

    /// Suggested file name without extension: `kaisha-report-2026-11-17`.
    public var baseName: String { "kaisha-report-\(date)" }

    // MARK: CSV

    public static let csvHeader = [
        "date", "session", "project", "branch", "first_seen", "last_seen", "working_h", "needs_you_h",
        "waiting_on_pr_h", "idle_h", "blocked_h", "input_tokens", "output_tokens", "cache_write_tokens",
        "cache_read_tokens", "total_tokens", "cost_usd", "session_id",
    ]

    /// RFC 4180 CSV, one row per session. Text cells are guarded against spreadsheet formula
    /// injection (a leading `=`, `+`, `-`, `@`, tab or CR gets a `'` prefix).
    public func csv(timeZone: TimeZone) -> String {
        let stamp = ISO8601DateFormatter()
        stamp.timeZone = timeZone
        stamp.formatOptions = [.withInternetDateTime]
        var lines = [Self.csvHeader.joined(separator: ",")]
        for row in rows {
            let tokens = row.usage.tokens
            let cells: [String] =
                [
                    date, Self.csvText(row.name), Self.csvText(row.project), Self.csvText(row.branch ?? ""),
                    row.firstSeen.map(stamp.string(from:)) ?? "", row.lastSeen.map(stamp.string(from:)) ?? "",
                ]
                + OfficeTimeLedger.Bucket.allCases.map { Self.hours(row.seconds[$0]) }
                + [tokens.input, tokens.output, tokens.cacheWrite, tokens.cacheRead, tokens.total].map(
                    String.init)
                + [Self.money(row.usage.costUSD, places: 4), row.sessionId]
            lines.append(cells.joined(separator: ","))
        }
        return lines.joined(separator: "\r\n") + "\r\n"
    }

    static func csvText(_ text: String) -> String {
        var value = text
        if let first = value.first, "=+-@\t\r".contains(first) { value = "'" + value }
        guard value.contains(where: { ",\"\r\n".contains($0) }) else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    // MARK: Markdown

    public func markdown(timeZone: TimeZone) -> String {
        let clock = DateFormatter()
        clock.locale = Locale(identifier: "en_US_POSIX")
        clock.timeZone = timeZone
        clock.dateFormat = "HH:mm"
        let full = DateFormatter()
        full.locale = Locale(identifier: "en_US_POSIX")
        full.timeZone = timeZone
        full.dateFormat = "yyyy-MM-dd HH:mm"

        let observed = rows.filter { $0.firstSeen != nil }.count
        let time = observedTime
        var lines = [
            "# Office report — \(date)",
            "",
            "Generated \(full.string(from: generatedAt)) by Kaisha. Time per state counts only while Kaisha was "
                + "running; tokens and cost are estimates from the session transcripts at list prices.",
            "",
            "## Summary",
            "",
            "- **Sessions:** \(rows.count)"
                + (observed == rows.count ? "" : " (\(observed) seen in the office)"),
            "- "
                + OfficeTimeLedger.Bucket.allCases.map { "**\($0.title):** \(Self.duration(time[$0]))" }
                .joined(separator: " · "),
            "- **Tokens:** \(Self.grouped(total.tokens.total)) · **Estimated cost:** $\(Self.money(total.costUSD, places: 2))",
            "",
        ]
        guard !rows.isEmpty else {
            lines.append("No sessions today.")
            return lines.joined(separator: "\n") + "\n"
        }
        lines += [
            "## Sessions",
            "",
            "| Session | Project | Branch | Seen | Working | Needs you | Waiting on PR | Idle | Blocked | Tokens | Cost |",
            "|---|---|---|---|--:|--:|--:|--:|--:|--:|--:|",
        ]
        for row in rows {
            let seen: String =
                if let first = row.firstSeen, let last = row.lastSeen {
                    "\(clock.string(from: first))–\(clock.string(from: last))"
                } else {
                    "—"
                }
            let cells =
                [Self.cell(row.name), Self.cell(row.project), Self.cell(row.branch ?? ""), seen]
                + OfficeTimeLedger.Bucket.allCases.map { Self.duration(row.seconds[$0]) }
                + [Self.grouped(row.usage.tokens.total), "$" + Self.money(row.usage.costUSD, places: 2)]
            lines.append("| " + cells.joined(separator: " | ") + " |")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// A table cell: one line, with Markdown table and inline syntax neutralized.
    static func cell(_ text: String) -> String {
        var value = text.replacingOccurrences(of: "\\", with: "\\\\")
        for character in ["|", "*", "_", "`", "[", "]", "<", ">"] {
            value = value.replacingOccurrences(of: character, with: "\\" + character)
        }
        return value.components(separatedBy: .newlines).joined(separator: " ")
    }

    // MARK: Formatting

    static func hours(_ seconds: Double) -> String { String(format: "%.2f", seconds / 3_600) }

    /// `3 h 05 m`, `12 m`, `0 m`.
    static func duration(_ seconds: Double) -> String {
        let minutes = Int((seconds / 60).rounded())
        return minutes >= 60
            ? String(format: "%d h %02d m", minutes / 60, minutes % 60) : "\(minutes) m"
    }

    static func money(_ value: Decimal, places: Int) -> String {
        var input = value
        var rounded = Decimal()
        NSDecimalRound(&rounded, &input, places, .plain)
        let text = NSDecimalNumber(decimal: rounded).stringValue
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        let fraction = parts.count > 1 ? String(parts[1]) : ""
        return String(parts[0]) + "." + fraction.padding(toLength: places, withPad: "0", startingAt: 0)
    }

    /// `12,345,678` (locale-independent).
    static func grouped(_ value: Int64) -> String {
        let digits = String(value.magnitude)
        var out = ""
        for (index, character) in digits.enumerated() {
            if index > 0, (digits.count - index).isMultiple(of: 3) { out.append(",") }
            out.append(character)
        }
        return (value < 0 ? "-" : "") + out
    }
}
