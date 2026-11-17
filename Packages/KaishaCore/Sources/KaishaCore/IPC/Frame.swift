import Foundation

/// Length-prefixed frames on the ingest socket (PRD §12.1): a 4-byte big-endian length, then
/// that many bytes of UTF-8 JSON. One frame per connection; bodies are capped at 256 KB.
public enum Frame {
    public static let headerBytes = 4
    public static let maxBodyBytes = 256 * 1024

    /// Header + body, or nil when the body is empty or over the cap.
    public static func encode(_ body: Data) -> Data? {
        guard !body.isEmpty, body.count <= maxBodyBytes else { return nil }
        let length = UInt32(body.count)
        var frame = Data([
            UInt8(truncatingIfNeeded: length >> 24), UInt8(truncatingIfNeeded: length >> 16),
            UInt8(truncatingIfNeeded: length >> 8), UInt8(truncatingIfNeeded: length),
        ])
        frame.append(body)
        return frame
    }

    /// The body length announced by a header, or nil when it is zero or over `maxBody`.
    public static func bodyLength(header: Data, maxBody: Int = maxBodyBytes) -> Int? {
        guard header.count == headerBytes else { return nil }
        let bytes = Array(header)
        let length = Int(bytes[0]) << 24 | Int(bytes[1]) << 16 | Int(bytes[2]) << 8 | Int(bytes[3])
        return (1...maxBody).contains(length) ? length : nil
    }

    /// Splits a complete frame (tests and in-process callers).
    public static func decode(_ frame: Data) -> Data? {
        guard frame.count > headerBytes,
            let length = bodyLength(header: frame.prefix(headerBytes)),
            frame.count == headerBytes + length
        else { return nil }
        return frame.dropFirst(headerBytes)
    }
}

/// The versioned envelope every frame body carries (PRD §12.1).
public struct IngestEnvelope: Sendable, Equatable {
    public enum Kind: String, Sendable { case hook, statusline }

    public static let currentVersion = 1
    /// The server accepts the current version and one previous one (none yet).
    public static let acceptedVersions: Set<Int> = [1]

    public var version: Int
    public var kind: Kind
    public var sentAt: Date?
    public var bridgeVersion: String?
    public var payload: [String: JSONValue]

    /// Builds a body around an already-serialized JSON object without re-parsing it.
    public static func body(kind: Kind, payload: Data, sentAt: Date, bridgeVersion: String) -> Data {
        let stamp = Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(sentAt)
        var body = Data(
            #"{"v":\#(currentVersion),"kind":"\#(kind.rawValue)","sentAt":"\#(stamp)","bridgeVersion":"\#(bridgeVersion)","payload":"#
                .utf8)
        body.append(payload)
        body.append(UInt8(ascii: "}"))
        return body
    }

    /// Validates version, kind and payload shape; anything else is dropped (no response to the caller).
    public static func decode(_ body: Data) -> IngestEnvelope? {
        guard body.count <= Frame.maxBodyBytes, let root = try? JSONValue(data: body),
            let version = root["v"]?.int, acceptedVersions.contains(version),
            let kind = root["kind"]?.string.flatMap(Kind.init(rawValue:)),
            let payload = root["payload"]?.object
        else { return nil }
        return IngestEnvelope(
            version: version, kind: kind, sentAt: root["sentAt"]?.string.flatMap(TranscriptRecord.parseDate),
            bridgeVersion: root["bridgeVersion"]?.string.map { Validate.clamp($0, maxLength: 32) }, payload: payload)
    }
}
