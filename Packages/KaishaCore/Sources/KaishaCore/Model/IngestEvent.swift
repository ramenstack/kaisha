import Foundation

/// The raw tool fields a display target can be derived from (FR-11). Held only long enough to
/// redact; never logged or persisted.
public struct ToolInputHints: Sendable, Equatable {
    public var filePath: String?
    public var command: String?
    public var url: String?
    public var pattern: String?
    public var subagentType: String?

    public init(
        filePath: String? = nil, command: String? = nil, url: String? = nil, pattern: String? = nil,
        subagentType: String? = nil
    ) {
        self.filePath = filePath
        self.command = command
        self.url = url
        self.pattern = pattern
        self.subagentType = subagentType
    }

    /// Keys of `tool_input` that may cross the socket (each value clamped to 2 KB by the minimizer).
    public static let allowedKeys: Set<String> = [
        "file_path", "notebook_path", "path", "command", "url", "pattern", "subagent_type",
    ]

    init(_ input: [String: JSONValue]?) {
        guard let input else { return }
        filePath = (input["file_path"] ?? input["notebook_path"] ?? input["path"])?.nonEmptyString.map {
            Validate.clamp($0)
        }
        command = input["command"]?.nonEmptyString.map { Validate.clamp($0) }
        url = input["url"]?.nonEmptyString.map { Validate.clamp($0) }
        pattern = input["pattern"]?.nonEmptyString.map { Validate.clamp($0) }
        subagentType = input["subagent_type"]?.nonEmptyString.map { Validate.clamp($0, maxLength: 64) }
    }

    public var isEmpty: Bool { self == ToolInputHints() }
}

/// One validated hook event (PRD §6.3 "Claude Code hooks", FR-9).
public struct HookEvent: Sendable, Equatable {
    public enum Name: String, Sendable, CaseIterable {
        case sessionStart = "SessionStart"
        case sessionEnd = "SessionEnd"
        case userPromptSubmit = "UserPromptSubmit"
        case preToolUse = "PreToolUse"
        case postToolUse = "PostToolUse"
        case postToolUseFailure = "PostToolUseFailure"
        case permissionRequest = "PermissionRequest"
        case notification = "Notification"
        case stop = "Stop"
        case stopFailure = "StopFailure"
        case subagentStart = "SubagentStart"
        case subagentStop = "SubagentStop"
        case preCompact = "PreCompact"
        case postCompact = "PostCompact"
    }

    public var sessionId: String
    public var name: Name
    public var receivedAt: Date
    /// When the bridge sent it (for time-to-notice).
    public var sentAt: Date?
    public var transcriptPath: String?
    public var cwd: String?
    public var toolName: String?
    public var toolUseId: String?
    public var tool: ToolInputHints
    public var notificationType: String?
    public var agentId: String?
    public var source: String?
    public var reason: String?
    /// StopFailure's error code (`rate_limit`, `server_error`, …) — never free text.
    public var errorCode: String?

    /// Events that are never dropped under queue pressure (PRD §12.1).
    public var isCritical: Bool { [.permissionRequest, .notification, .stop].contains(name) }

    /// Top-level hook fields that may cross the socket.
    public static let allowedKeys: Set<String> = [
        "session_id", "transcript_path", "cwd", "hook_event_name", "tool_name", "tool_use_id", "tool_input",
        "notification_type", "agent_id", "agent_type", "source", "reason", "error", "trigger", "permission_mode",
    ]

    public init?(payload: [String: JSONValue], receivedAt: Date) {
        guard let sessionId = payload["session_id"]?.string, Validate.isSessionId(sessionId),
            let name = payload["hook_event_name"]?.string.flatMap(Name.init(rawValue:))
        else { return nil }
        self.sessionId = sessionId
        self.name = name
        self.receivedAt = receivedAt
        transcriptPath = payload["transcript_path"]?.nonEmptyString.map { Validate.clamp($0) }
        cwd = payload["cwd"]?.nonEmptyString.map { Validate.clamp($0) }
        toolName = payload["tool_name"]?.nonEmptyString.map { Validate.clamp($0, maxLength: 128) }
        toolUseId = payload["tool_use_id"]?.nonEmptyString.map { Validate.clamp($0, maxLength: 128) }
        tool = ToolInputHints(payload["tool_input"]?.object)
        notificationType = payload["notification_type"]?.nonEmptyString.map { Validate.clamp($0, maxLength: 64) }
        agentId = payload["agent_id"]?.nonEmptyString.map { Validate.clamp($0, maxLength: 128) }
        source = payload["source"]?.nonEmptyString.map { Validate.clamp($0, maxLength: 32) }
        reason = payload["reason"]?.nonEmptyString.map { Validate.clamp($0, maxLength: 64) }
        let error = payload["error"]?.nonEmptyString
        errorCode = error.flatMap { $0.count <= 64 && $0.allSatisfy { $0.isLetter || $0 == "_" } ? $0 : nil }
    }
}

/// The parts of a status line snapshot Kaisha uses (FR-14, FR-15, FR-12).
public struct StatusLineSnapshot: Sendable, Equatable {
    public struct Limit: Sendable, Equatable, Codable {
        /// 0–100.
        public var usedPercentage: Double
        public var resetsAt: Date?

        public init(usedPercentage: Double, resetsAt: Date?) {
            self.usedPercentage = usedPercentage
            self.resetsAt = resetsAt
        }

        /// Unix epoch seconds (milliseconds tolerated). Anything not finite, not positive or past 2100
        /// is dropped: a huge value would later trap converting the countdown to `Int`, on every launch
        /// once saved in `limits.json`.
        public static func resetDate(epoch value: Double) -> Date? {
            guard value.isFinite, value > 0 else { return nil }
            let seconds = value > 10_000_000_000 ? value / 1000 : value
            guard seconds < 4_102_444_800 else { return nil }
            return Date(timeIntervalSince1970: seconds)
        }
    }

    public var sessionId: String
    public var receivedAt: Date
    public var fiveHour: Limit?
    public var sevenDay: Limit?
    public var costUSD: Decimal?
    public var contextUsedPercentage: Double?
    public var modelId: String?
    public var modelDisplayName: String?
    public var pr: StatusLinePullRequest?

    /// Top-level status line fields that may cross the socket.
    public static let allowedKeys: Set<String> = [
        "session_id", "transcript_path", "cwd", "model", "workspace", "cost", "context_window", "rate_limits", "pr",
        "version",
    ]

    public init?(payload: [String: JSONValue], receivedAt: Date) {
        guard let sessionId = payload["session_id"]?.string, Validate.isSessionId(sessionId) else { return nil }
        self.sessionId = sessionId
        self.receivedAt = receivedAt
        fiveHour = Self.limit(payload["rate_limits"]?["five_hour"])
        sevenDay = Self.limit(payload["rate_limits"]?["seven_day"])
        if let cost = payload["cost"]?["total_cost_usd"]?.double, cost >= 0, cost < 1_000_000 {
            costUSD = Decimal(string: String(format: "%.6f", cost))
        }
        contextUsedPercentage = payload["context_window"]?["used_percentage"]?.double.map { min(100, max(0, $0)) }
        modelId = payload["model"]?["id"]?.nonEmptyString.map { Validate.clamp($0, maxLength: 64) }
        modelDisplayName = payload["model"]?["display_name"]?.nonEmptyString.map { Validate.clamp($0, maxLength: 64) }
        if let number = payload["pr"]?["number"]?.int, number > 0 {
            pr = StatusLinePullRequest(
                number: number,
                url: payload["pr"]?["url"]?.string.flatMap(URL.init(string:)).flatMap {
                    $0.scheme == "https" ? $0 : nil
                },
                review: payload["pr"]?["review_state"]?.string.flatMap(StatusLinePullRequest.Review.init(rawValue:)))
        }
    }

    /// `resets_at` is documented as Unix epoch seconds; tolerate milliseconds and ISO strings.
    private static func limit(_ value: JSONValue?) -> Limit? {
        guard let value, let used = value["used_percentage"]?.double else { return nil }
        var resets: Date?
        if let number = value["resets_at"]?.double {
            resets = Limit.resetDate(epoch: number)
        } else if let string = value["resets_at"]?.string {
            resets = TranscriptRecord.parseDate(string)
        }
        return Limit(usedPercentage: min(100, max(0, used)), resetsAt: resets)
    }
}

/// The status line's `pr` object (absent when no PR is found).
public struct StatusLinePullRequest: Sendable, Equatable {
    public enum Review: String, Sendable { case approved, pending, changesRequested = "changes_requested", draft }
    public var number: Int
    public var url: URL?
    public var review: Review?
}

/// Anything the ingest socket delivers, after validation.
public enum IngestEvent: Sendable, Equatable {
    case hook(HookEvent)
    case statusLine(StatusLineSnapshot)

    public var isCritical: Bool {
        if case .hook(let event) = self { return event.isCritical }
        return false
    }

    public var sessionId: String {
        switch self {
        case .hook(let event): event.sessionId
        case .statusLine(let snapshot): snapshot.sessionId
        }
    }

    /// Decodes and validates one frame body; nil for anything off-contract.
    public static func decode(_ body: Data, receivedAt: Date) -> IngestEvent? {
        guard let envelope = IngestEnvelope.decode(body) else { return nil }
        switch envelope.kind {
        case .hook:
            var event = HookEvent(payload: envelope.payload, receivedAt: receivedAt)
            event?.sentAt = envelope.sentAt
            return event.map(IngestEvent.hook)
        case .statusline:
            return StatusLineSnapshot(payload: envelope.payload, receivedAt: receivedAt).map(IngestEvent.statusLine)
        }
    }
}
