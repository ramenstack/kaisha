import Foundation

/// Where a Claude Code session was started from.
public enum Entrypoint: Sendable, Equatable, Hashable {
    case cli
    case claudeDesktop
    case other(String)

    public init(raw: String?) {
        switch raw?.lowercased() {
        case "cli": self = .cli
        case "claude-desktop": self = .claudeDesktop
        case let value?: self = .other(value)
        case nil: self = .other("unknown")
        }
    }

    public var displayName: String {
        switch self {
        case .cli: "Terminal"
        case .claudeDesktop: "Desktop app"
        case .other(let value): value
        }
    }
}

/// One `<root>/sessions/<pid>.json` file — Claude Code's live session registry.
///
/// **Undocumented format** (observed on Claude Code 2.1.325): decoded tolerantly,
/// unknown fields ignored, and the entry rejected only when identity fields are missing.
public struct RegistryEntry: Sendable, Equatable {
    public enum Status: Sendable, Equatable, Hashable {
        case busy
        case idle
        case waiting
        case other(String)

        public init(raw: String?) {
            switch raw?.lowercased() {
            case "busy": self = .busy
            case "idle": self = .idle
            case "waiting": self = .waiting
            case let value?: self = .other(value)
            case nil: self = .other("unknown")
            }
        }
    }

    public let pid: Int32
    public let sessionId: String
    public let cwd: String
    public let name: String?
    public let status: Status
    public let kind: String?
    public let entrypoint: Entrypoint
    public let tmux: String?
    /// Desktop app sessions: `local_<uuid>`, used for the `claude://code/continue` deep link (FR-23).
    public let hostSessionId: String?
    public let startedAt: Date?
    public let statusUpdatedAt: Date?
    public let procStart: String?
    public let version: String?

    public init?(json: JSONValue) {
        guard let pid = json["pid"]?.int, pid > 0, pid <= Int(Int32.max),
            let sessionId = json["sessionId"]?.nonEmptyString, Validate.isSessionId(sessionId),
            let cwd = json["cwd"]?.nonEmptyString
        else { return nil }

        self.pid = Int32(pid)
        self.sessionId = sessionId
        self.cwd = Validate.clamp(cwd, maxLength: 1024)
        self.name = json["name"]?.nonEmptyString.map { Validate.clamp($0, maxLength: 200) }
        self.status = Status(raw: json["status"]?.nonEmptyString)
        self.kind = json["kind"]?.nonEmptyString
        self.entrypoint = Entrypoint(raw: json["entrypoint"]?.nonEmptyString)
        self.tmux = json["tmux"]?.nonEmptyString.map { Validate.clamp($0, maxLength: 256) }
        self.hostSessionId = json["hostSessionId"]?.nonEmptyString.flatMap { Validate.isHostSessionId($0) ? $0 : nil }
        self.startedAt = json["startedAt"]?.epochMillisecondsDate
        self.statusUpdatedAt = json["statusUpdatedAt"]?.epochMillisecondsDate
        self.procStart = json["procStart"]?.nonEmptyString
        self.version = json["version"]?.nonEmptyString
    }

    public init?(data: Data) {
        guard let json = try? JSONValue(data: data) else { return nil }
        self.init(json: json)
    }
}
