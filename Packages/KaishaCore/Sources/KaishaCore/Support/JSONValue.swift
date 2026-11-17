import Foundation

/// A tolerant, `Sendable` JSON tree for loosely specified external payloads
/// (Claude Code registry files, `claude agents --json`, hook and status line stdin).
///
/// Decoding never fails on unexpected shapes: callers pull the fields they need
/// and ignore everything else.
public enum JSONValue: Sendable, Equatable {
    case string(String)
    case number(Double)
    case bool(Bool)
    case object([String: JSONValue])
    case array([JSONValue])
    case null

    /// Parses `data` as JSON. Throws only when the bytes are not JSON at all.
    public init(data: Data) throws {
        let object = try JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed])
        self = JSONValue(any: object)
    }

    init(any value: Any) {
        switch value {
        case let string as String:
            self = .string(string)
        case let number as NSNumber:
            if CFGetTypeID(number) == CFBooleanGetTypeID() {
                self = .bool(number.boolValue)
            } else {
                self = .number(number.doubleValue)
            }
        case let dictionary as [String: Any]:
            self = .object(dictionary.mapValues { JSONValue(any: $0) })
        case let array as [Any]:
            self = .array(array.map { JSONValue(any: $0) })
        default:
            self = .null
        }
    }

    public subscript(key: String) -> JSONValue? {
        guard case .object(let object) = self else { return nil }
        return object[key]
    }

    public var string: String? {
        guard case .string(let value) = self else { return nil }
        return value
    }

    /// The string value when present and non-empty after trimming whitespace.
    public var nonEmptyString: String? {
        guard let value = string?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value
    }

    public var double: Double? {
        guard case .number(let value) = self, value.isFinite else { return nil }
        return value
    }

    public var int: Int? {
        guard let value = double else { return nil }
        return Int(exactly: value.rounded(.towardZero))
    }

    public var bool: Bool? {
        guard case .bool(let value) = self else { return nil }
        return value
    }

    public var array: [JSONValue]? {
        guard case .array(let value) = self else { return nil }
        return value
    }

    public var object: [String: JSONValue]? {
        guard case .object(let value) = self else { return nil }
        return value
    }

    /// Foundation form for `JSONSerialization`, with every string clamped and depth bounded.
    public func foundationObject(maxString: Int = 2048, depth: Int = 8) -> Any {
        switch self {
        case .string(let value): return Validate.clamp(value, maxLength: maxString)
        case .number(let value): return value
        case .bool(let value): return value
        case .null: return NSNull()
        case .object(let object):
            guard depth > 0 else { return NSNull() }
            return object.mapValues { $0.foundationObject(maxString: maxString, depth: depth - 1) }
        case .array(let array):
            guard depth > 0 else { return NSNull() }
            return array.prefix(64).map { $0.foundationObject(maxString: maxString, depth: depth - 1) }
        }
    }

    /// Interprets a number as Unix epoch **milliseconds** (Claude Code's registry/agents format).
    public var epochMillisecondsDate: Date? {
        guard let value = double, value > 0 else { return nil }
        return Date(timeIntervalSince1970: value / 1000)
    }
}
