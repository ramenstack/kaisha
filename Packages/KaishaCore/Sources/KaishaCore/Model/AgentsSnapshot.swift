import Foundation

/// One element of `claude agents --json` (documented: code.claude.com/docs/en/agent-view.md).
public struct AgentEntry: Sendable, Equatable {
    public let id: String?
    public let sessionId: String
    public let pid: Int32?
    public let name: String?
    public let cwd: String?
    /// `interactive` | `background`
    public let kind: String?
    /// `working` | `blocked` | `done` | `failed` | `stopped` (background sessions)
    public let state: String?
    /// `busy` | `waiting` | `idle` (interactive sessions)
    public let status: String?
    /// e.g. `permission prompt`, `input needed`, `sandbox request`, `worker request`, `dialog open`
    public let waitingFor: String?
    public let startedAt: Date?

    public init?(json: JSONValue) {
        guard let sessionId = (json["sessionId"]?.nonEmptyString ?? json["id"]?.nonEmptyString),
            Validate.isSessionId(sessionId)
        else { return nil }
        self.sessionId = sessionId
        self.id = json["id"]?.nonEmptyString
        if let pid = json["pid"]?.int, pid > 0, pid <= Int(Int32.max) {
            self.pid = Int32(pid)
        } else {
            self.pid = nil
        }
        self.name = json["name"]?.nonEmptyString.map { Validate.clamp($0, maxLength: 200) }
        self.cwd = json["cwd"]?.nonEmptyString.map { Validate.clamp($0, maxLength: 1024) }
        self.kind = json["kind"]?.nonEmptyString?.lowercased()
        self.state = json["state"]?.nonEmptyString?.lowercased()
        self.status = json["status"]?.nonEmptyString?.lowercased()
        self.waitingFor = json["waitingFor"]?.nonEmptyString.map { Validate.clamp($0.lowercased(), maxLength: 120) }
        self.startedAt = json["startedAt"]?.epochMillisecondsDate
    }
}

/// A parsed `claude agents --json` result for one Claude root.
public struct AgentsSnapshot: Sendable, Equatable {
    public let rootId: String
    public let entries: [AgentEntry]
    public let capturedAt: Date

    public init(rootId: String, entries: [AgentEntry], capturedAt: Date) {
        self.rootId = rootId
        self.entries = entries
        self.capturedAt = capturedAt
    }

    /// Returns `nil` unless the output is a JSON array; malformed elements are skipped.
    public static func parse(_ data: Data, rootId: String, capturedAt: Date) -> AgentsSnapshot? {
        guard let json = try? JSONValue(data: data), let items = json.array else { return nil }
        return AgentsSnapshot(rootId: rootId, entries: items.compactMap(AgentEntry.init(json:)), capturedAt: capturedAt)
    }
}
