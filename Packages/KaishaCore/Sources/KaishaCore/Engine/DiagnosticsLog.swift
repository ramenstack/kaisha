import Foundation

/// One event, metadata only (PRD §11 `ActivityEvent`): never content, inputs, paths or names.
public struct ActivityEvent: Sendable, Equatable, Identifiable {
    public enum Source: String, Sendable { case registry, agents, hook, statusLine, transcript, github, limitsCheck }

    public let id: Int
    public let at: Date
    public let source: Source
    /// First 8 characters of the session id (enough to tell sessions apart in a support report).
    public let session: String?
    /// Event or activity name (`PermissionRequest`, `needsPermission`, `scan`, …).
    public let kind: String
    public let tool: String?
}

/// The last 200 events and time-to-notice samples for the Diagnostics window (FR-29).
public struct DiagnosticsLog: Sendable, Equatable {
    public static let capacity = 200
    /// Upper bounds (seconds) of the time-to-notice buckets; the last bucket is open-ended.
    public static let bucketBounds: [TimeInterval] = [0.1, 0.25, 0.5, 1, 2]

    public private(set) var events: [ActivityEvent] = []
    /// Counts per bucket: < 100 ms, < 250 ms, < 500 ms, < 1 s, < 2 s, ≥ 2 s.
    public private(set) var noticeBuckets = Array(repeating: 0, count: bucketBounds.count + 1)
    private var nextId = 0

    public init() {}

    public mutating func record(
        _ source: ActivityEvent.Source, kind: String, session: String? = nil, tool: String? = nil, at: Date
    ) {
        nextId += 1
        events.append(
            ActivityEvent(
                id: nextId, at: at, source: source, session: session.map { String($0.prefix(8)) },
                kind: Validate.clamp(kind, maxLength: 40), tool: tool.map { Validate.clamp($0, maxLength: 40) }))
        if events.count > Self.capacity { events.removeFirst(events.count - Self.capacity) }
    }

    /// How long from the event leaving the bridge to the office showing it.
    public mutating func recordNotice(_ seconds: TimeInterval) {
        guard seconds >= 0, seconds < 3600 else { return }
        let bucket = Self.bucketBounds.firstIndex { seconds < $0 } ?? Self.bucketBounds.count
        noticeBuckets[bucket] += 1
    }

    public static let bucketLabels = ["<100 ms", "<250 ms", "<500 ms", "<1 s", "<2 s", "≥2 s"]
}

/// Everything the Diagnostics window shows, in one value.
public struct DiagnosticsSnapshot: Sendable, Equatable {
    public var health: SourceHealth
    public var log: DiagnosticsLog
    public var ingest: IngestServer.Stats?
    public var sessions: [SessionState]
    public var generatedAt: Date

    /// "Copy diagnostics": health, counts and versions — no names, paths, targets or content.
    public func report(appVersion: String, osVersion: String) -> String {
        var lines = [
            "Kaisha \(appVersion) · macOS \(osVersion) · \(generatedAt.formatted(.iso8601))",
            "Sessions: \(sessions.count) ("
                + Dictionary(grouping: sessions, by: { $0.activity.code })
                .map { "\($0.key) \($0.value.count)" }.sorted().joined(separator: ", ") + ")",
            "Registry: last scan \(stamp(health.registryLastScan)), missing roots \(health.missingRoots.count)",
            "Agents CLI: \(health.claudeCLIPath == nil ? "not found" : "found"), last OK \(stamp(health.agentsLastSuccess)),"
                + " error \(health.agentsLastError == nil ? "none" : "yes")",
            "Transcripts: last read \(stamp(health.transcriptsLastRead)), backlog \(health.transcriptBacklogBytes) bytes",
            "Hooks: listening \(health.ingestListening), last event \(stamp(health.hooksLastEvent)),"
                + " invalid frames \(health.ingestInvalidFrames)",
            "Status line: last \(stamp(health.statusLineLastEvent))",
            "GitHub CLI: \(String(describing: health.github))",
        ]
        if let ingest {
            lines.append(
                "Ingest: accepted \(ingest.accepted), dropped \(ingest.dropped), rejected peers"
                    + " \(ingest.socket.rejectedPeers), oversized \(ingest.socket.oversized)")
        }
        lines.append(
            "Time to notice: "
                + zip(DiagnosticsLog.bucketLabels, log.noticeBuckets).map { "\($0) \($1)" }
                .joined(separator: ", "))
        lines.append("Recent events (\(log.events.count)):")
        lines += log.events.suffix(50).map { event in
            "  \(event.at.formatted(.iso8601.time(includingFractionalSeconds: true))) \(event.source.rawValue)"
                + " \(event.kind)\(event.tool.map { " \($0)" } ?? "")\(event.session.map { " #\($0)" } ?? "")"
        }
        return lines.joined(separator: "\n")
    }

    private func stamp(_ date: Date?) -> String {
        date.map { "\(Int(generatedAt.timeIntervalSince($0)))s ago" } ?? "never"
    }
}
