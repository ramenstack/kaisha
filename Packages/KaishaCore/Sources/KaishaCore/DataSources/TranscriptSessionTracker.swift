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
    /// From the newest main-chain response that used the prompt cache (FR-34).
    public var promptCache: PromptCache?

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
    /// When the newest main-chain user line (prompt or tool result) was written: the next request
    /// goes out right after it, so it marks when that request refreshed the cache.
    private var lastUserAt: Date?
    /// The response the prompt cache was last refreshed by, and the TTL of the newest write.
    private var cacheMessageKey: String?
    private var cacheTTL: TimeInterval?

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
            applyCache(record)
            for use in record.toolUses where !pending.contains(where: { $0.id == use.id }) {
                pending.append(Pending(id: use.id, name: use.name, at: record.at))
            }
            if pending.count > Self.maxPending { pending.removeFirst(pending.count - Self.maxPending) }
        case .user:
            if let at = record.at { lastUserAt = at }
            let finished = Set(record.toolResultIds)
            pending.removeAll { finished.contains($0.id) }
        case .other:
            break
        }
        info.inFlightTool = pending.last?.name
        info.inFlightSince = pending.last?.at
    }

    /// A response that read or wrote the cache refreshed it when its request went out. One response
    /// spans several lines (one per content block, tool results in between), so only its first line
    /// counts. Without a preceding user line (a tail read from mid-file) its first line stands in.
    private mutating func applyCache(_ record: TranscriptRecord) {
        guard let usage = record.usage, let key = record.messageKey, let at = record.at,
            usage.cacheRead > 0 || usage.cacheWrite > 0
        else { return }
        if let ttl = PromptCache.ttl(of: usage) { cacheTTL = ttl }
        guard key != cacheMessageKey else { return }
        cacheMessageKey = key
        let sentAt = lastUserAt.map { min($0, at) } ?? at
        info.promptCache = PromptCache(refreshedAt: sentAt, ttl: cacheTTL ?? PromptCache.fiveMinutes)
    }
}
