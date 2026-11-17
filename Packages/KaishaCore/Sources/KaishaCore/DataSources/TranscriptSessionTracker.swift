import Foundation

/// What the office learns about a live session from its transcript (FR-3).
public struct TranscriptSessionInfo: Sendable, Equatable {
    public var rootId: String
    public var sessionId: String
    public var gitBranch: String?
    public var model: String?
    /// The newest main-chain `tool_use` without a matching `tool_result`.
    public var inFlightTool: String?
    public var inFlightSince: Date?
    public var lastRecordAt: Date?

    public init(rootId: String, sessionId: String) {
        self.rootId = rootId
        self.sessionId = sessionId
    }
}

/// Folds records from one main transcript into `TranscriptSessionInfo`. Sidechain (subagent)
/// records never drive the main session's activity.
struct TranscriptSessionTracker: Sendable {
    private(set) var info: TranscriptSessionInfo
    private struct Pending {
        let id: String
        let name: String
        let at: Date?
    }

    /// In-flight tool uses, oldest first (bounded).
    private var pending: [Pending] = []
    private static let maxPending = 32

    init(rootId: String, sessionId: String) {
        info = TranscriptSessionInfo(rootId: rootId, sessionId: sessionId)
    }

    mutating func apply(_ record: TranscriptRecord) {
        if let branch = record.gitBranch { info.gitBranch = branch }
        if let at = record.at { info.lastRecordAt = max(info.lastRecordAt ?? at, at) }
        guard !record.isSidechain else { return }

        switch record.kind {
        case .assistant:
            if let model = record.model { info.model = model }
            for use in record.toolUses where !pending.contains(where: { $0.id == use.id }) {
                pending.append(Pending(id: use.id, name: use.name, at: record.at))
            }
            if pending.count > Self.maxPending { pending.removeFirst(pending.count - Self.maxPending) }
        case .user:
            let finished = Set(record.toolResultIds)
            pending.removeAll { finished.contains($0.id) }
        case .other:
            break
        }
        info.inFlightTool = pending.last?.name
        info.inFlightSince = pending.last?.at
    }
}
