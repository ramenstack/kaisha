import Foundation

/// Plan limits from the `rate_limit_event` that a headless `claude -p --output-format stream-json`
/// request prints (ADR-0007, FR-14).
///
/// The Agent SDK documents the event's `rate_limit_info`: `status`, `resets_at`, `rate_limit_type`
/// (`five_hour`, `seven_day`, …) and `utilization` (0.0–1.0). Claude Code 2.1.333 prints it in
/// camelCase, with the binding window's type and reset at the top level and both windows, each with
/// `utilization` and `resetsAt`, under `unifiedWindows` (observed 2026-12-02; the docs don't list
/// `unifiedWindows`). Kaisha reads `unifiedWindows` and falls back to the top-level window, so it
/// still shows one bar if that field goes away. Both spellings are accepted.
public enum RateLimitEvent {
    /// The last `rate_limit_event` in `streamJSON` with a 5-hour or weekly window, or nil.
    /// Only that event's numbers are read; every other line is skipped unparsed.
    public static func limits(streamJSON data: Data, rootId: String, capturedAt: Date) -> PlanLimits? {
        let marker = Data("rate_limit_event".utf8)
        var found: PlanLimits?
        for line in data.split(separator: UInt8(ascii: "\n")) where line.range(of: marker) != nil {
            guard let json = try? JSONValue(data: Data(line)), json["type"]?.string == "rate_limit_event",
                let info = json["rate_limit_info"]
            else { continue }
            if let limits = limits(info: info, rootId: rootId, capturedAt: capturedAt) { found = limits }
        }
        return found
    }

    static func limits(info: JSONValue, rootId: String, capturedAt: Date) -> PlanLimits? {
        var fiveHour: StatusLineSnapshot.Limit?
        var sevenDay: StatusLineSnapshot.Limit?
        if let windows = info["unifiedWindows"] ?? info["unified_windows"] {
            fiveHour = limit(windows["five_hour"])
            sevenDay = limit(windows["seven_day"])
        }
        if fiveHour == nil, sevenDay == nil {
            // The documented fields: one window, the one closest to its limit.
            let type = (info["rateLimitType"] ?? info["rate_limit_type"])?.string
            switch type {
            case "five_hour": fiveHour = limit(info)
            case "seven_day": sevenDay = limit(info)
            default: break
            }
        }
        guard fiveHour != nil || sevenDay != nil else { return nil }
        return PlanLimits(
            rootId: rootId, capturedAt: capturedAt, fiveHour: fiveHour, sevenDay: sevenDay, source: .check)
    }

    /// `utilization` is 0.0–1.0 (documented); shown as a percentage with one decimal, capped at 100.
    /// `resetsAt` is Unix epoch seconds; milliseconds and ISO strings are tolerated.
    static func limit(_ value: JSONValue?) -> StatusLineSnapshot.Limit? {
        guard let value, let utilization = value["utilization"]?.double, utilization.isFinite else { return nil }
        let percentage = min(100, max(0, (utilization * 1000).rounded() / 10))
        var resets: Date?
        if let number = (value["resetsAt"] ?? value["resets_at"])?.double, number > 0 {
            resets = Date(timeIntervalSince1970: number > 10_000_000_000 ? number / 1000 : number)
        } else if let string = (value["resetsAt"] ?? value["resets_at"])?.string {
            resets = TranscriptRecord.parseDate(string)
        }
        return StatusLineSnapshot.Limit(usedPercentage: percentage, resetsAt: resets)
    }
}
