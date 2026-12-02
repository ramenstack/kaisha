import Foundation

/// The only things Kaisha takes from one transcript line (FR-3): branch, model, usage and tool
/// ids/names. Message text, tool inputs and tool results are never decoded into memory.
public struct TranscriptRecord: Sendable, Equatable {
    public enum Kind: Sendable, Equatable { case assistant, user, other }

    public struct ToolUse: Sendable, Equatable {
        public var id: String
        public var name: String
    }

    public var kind: Kind
    public var sessionId: String?
    public var at: Date?
    public var gitBranch: String?
    public var isSidechain: Bool
    public var model: String?
    /// `message.id` + `requestId`, the usage dedup key.
    public var messageKey: String?
    public var usage: TokenCounts?
    public var isFast: Bool
    public var toolUses: [ToolUse]
    public var toolResultIds: [String]

    /// The most any one usage field of one response can count. Real responses stay far below it (a
    /// context window is about a million tokens); it keeps a corrupt line from overflowing the totals.
    public static let maxTokenCount: Int64 = 1_000_000_000

    /// Parses one JSONL line; nil when it isn't a JSON object. Unknown fields are ignored.
    public static func parse(_ line: Data) -> TranscriptRecord? {
        guard let raw = try? JSONDecoder().decode(RawLine.self, from: line) else { return nil }
        let kind: Kind =
            switch raw.type {
            case "assistant": .assistant
            case "user": .user
            default: .other
            }
        let message = raw.message
        var record = TranscriptRecord(
            kind: kind,
            sessionId: raw.sessionId.flatMap { Validate.isSessionId($0) ? $0 : nil },
            at: raw.timestamp.flatMap(parseDate),
            gitBranch: raw.gitBranch.flatMap { $0.isEmpty ? nil : Validate.clamp($0, maxLength: 256) },
            isSidechain: raw.isSidechain ?? false,
            model: nil, messageKey: nil, usage: nil, isFast: false, toolUses: [], toolResultIds: [])

        guard let message, kind != .other else { return record }
        let content = message.content ?? []
        if kind == .assistant {
            if let model = message.model, model != "<synthetic>", !model.isEmpty {
                record.model = Validate.clamp(model, maxLength: 64)
            }
            if let id = message.id, let usage = message.usage {
                record.messageKey =
                    Validate.clamp(id, maxLength: 128) + "|" + Validate.clamp(raw.requestId ?? "", maxLength: 128)
                record.usage = usage.tokens
                record.isFast = usage.speed == "fast"
            }
            record.toolUses = content.compactMap { item in
                guard item.type == "tool_use", let id = item.id, let name = item.name, !name.isEmpty else { return nil }
                return ToolUse(id: Validate.clamp(id, maxLength: 128), name: Validate.clamp(name, maxLength: 128))
            }
        } else {
            record.toolResultIds = content.compactMap { item in
                guard item.type == "tool_result", let id = item.toolUseId else { return nil }
                return Validate.clamp(id, maxLength: 128)
            }
        }
        return record
    }

    private static let fractional = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
    private static let whole = Date.ISO8601FormatStyle()

    static func parseDate(_ value: String) -> Date? {
        (try? fractional.parse(value)) ?? (try? whole.parse(value))
    }
}

// MARK: - Tolerant raw shapes (every field optional, type mismatches ignored)

private struct RawLine: Decodable {
    let type: String?
    let sessionId: String?
    let timestamp: String?
    let gitBranch: String?
    let isSidechain: Bool?
    let requestId: String?
    let message: RawMessage?

    enum CodingKeys: String, CodingKey { case type, sessionId, timestamp, gitBranch, isSidechain, requestId, message }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try? c.decodeIfPresent(String.self, forKey: .type)
        sessionId = try? c.decodeIfPresent(String.self, forKey: .sessionId)
        timestamp = try? c.decodeIfPresent(String.self, forKey: .timestamp)
        gitBranch = try? c.decodeIfPresent(String.self, forKey: .gitBranch)
        isSidechain = try? c.decodeIfPresent(Bool.self, forKey: .isSidechain)
        requestId = try? c.decodeIfPresent(String.self, forKey: .requestId)
        message = try? c.decodeIfPresent(RawMessage.self, forKey: .message)
    }
}

private struct RawMessage: Decodable {
    let id: String?
    let model: String?
    let usage: RawUsage?
    /// nil when `content` is a plain string (user prompts) — that text is never read.
    let content: [RawContent]?

    enum CodingKeys: String, CodingKey { case id, model, usage, content }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try? c.decodeIfPresent(String.self, forKey: .id)
        model = try? c.decodeIfPresent(String.self, forKey: .model)
        usage = try? c.decodeIfPresent(RawUsage.self, forKey: .usage)
        content = try? c.decodeIfPresent([RawContent].self, forKey: .content)
    }
}

private struct RawContent: Decodable {
    let type: String?
    let id: String?
    let name: String?
    let toolUseId: String?

    enum CodingKeys: String, CodingKey {
        case type, id, name
        case toolUseId = "tool_use_id"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        type = try? c.decodeIfPresent(String.self, forKey: .type)
        id = try? c.decodeIfPresent(String.self, forKey: .id)
        name = try? c.decodeIfPresent(String.self, forKey: .name)
        toolUseId = try? c.decodeIfPresent(String.self, forKey: .toolUseId)
    }
}

private struct RawUsage: Decodable {
    let input: Int64
    let output: Int64
    let cacheCreation: Int64
    let cacheRead: Int64
    let ephemeral5m: Int64?
    let ephemeral1h: Int64?
    let speed: String?

    enum CodingKeys: String, CodingKey {
        case input = "input_tokens"
        case output = "output_tokens"
        case cacheCreation = "cache_creation_input_tokens"
        case cacheRead = "cache_read_input_tokens"
        case breakdown = "cache_creation"
        case speed
    }

    enum BreakdownKeys: String, CodingKey {
        case ephemeral5m = "ephemeral_5m_input_tokens"
        case ephemeral1h = "ephemeral_1h_input_tokens"
    }

    init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func count(_ key: CodingKeys) -> Int64 {
            min(TranscriptRecord.maxTokenCount, max(0, (try? c.decodeIfPresent(Int64.self, forKey: key)) ?? 0))
        }
        input = count(.input)
        output = count(.output)
        cacheCreation = count(.cacheCreation)
        cacheRead = count(.cacheRead)
        speed = try? c.decodeIfPresent(String.self, forKey: .speed)
        let breakdown = try? c.nestedContainer(keyedBy: BreakdownKeys.self, forKey: .breakdown)
        ephemeral5m = try? breakdown?.decodeIfPresent(Int64.self, forKey: .ephemeral5m)
        ephemeral1h = try? breakdown?.decodeIfPresent(Int64.self, forKey: .ephemeral1h)
    }

    /// Splits cache writes by TTL; without a breakdown they are all priced as 5-minute writes.
    var tokens: TokenCounts {
        let hour = min(max(0, ephemeral1h ?? 0), cacheCreation)
        return TokenCounts(
            input: input, output: output, cacheWrite5m: cacheCreation - hour, cacheWrite1h: hour, cacheRead: cacheRead)
    }
}
