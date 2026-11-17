import Foundation

/// Order-preserving JSON for editing the user's `settings.json` with the smallest possible diff:
/// key order and number spellings survive a round trip, and output uses the agent CLI's own
/// 2-space style. Strict RFC 8259 — comments or trailing commas (JSONC) are rejected, so the
/// installer refuses rather than guessing (FR-7).
public indirect enum OrderedJSON: Equatable, Sendable {
    case object([(key: String, value: OrderedJSON)])
    case array([OrderedJSON])
    case string(String)
    /// The number exactly as written.
    case number(String)
    case bool(Bool)
    case null

    public static func == (lhs: OrderedJSON, rhs: OrderedJSON) -> Bool {
        switch (lhs, rhs) {
        case (.object(let a), .object(let b)):
            a.count == b.count && zip(a, b).allSatisfy { $0.key == $1.key && $0.value == $1.value }
        case (.array(let a), .array(let b)): a == b
        case (.string(let a), .string(let b)): a == b
        case (.number(let a), .number(let b)): a == b
        case (.bool(let a), .bool(let b)): a == b
        case (.null, .null): true
        default: false
        }
    }

    // MARK: Access

    public subscript(key: String) -> OrderedJSON? {
        guard case .object(let pairs) = self else { return nil }
        return pairs.first { $0.key == key }?.value
    }

    public var stringValue: String? {
        if case .string(let value) = self { return value }
        return nil
    }

    public var arrayValue: [OrderedJSON]? {
        if case .array(let value) = self { return value }
        return nil
    }

    public var isObject: Bool {
        if case .object = self { return true }
        return false
    }

    /// Sets (or appends) a key, keeping its position if it already exists.
    public mutating func set(_ key: String, _ value: OrderedJSON) {
        guard case .object(var pairs) = self else { return }
        if let index = pairs.firstIndex(where: { $0.key == key }) {
            pairs[index].value = value
        } else {
            pairs.append((key, value))
        }
        self = .object(pairs)
    }

    public mutating func remove(_ key: String) {
        guard case .object(var pairs) = self else { return }
        pairs.removeAll { $0.key == key }
        self = .object(pairs)
    }

    /// Order-insensitive equality for objects (what "semantically equal" means for settings).
    public func semanticallyEquals(_ other: OrderedJSON) -> Bool {
        switch (self, other) {
        case (.object(let a), .object(let b)):
            guard a.count == b.count else { return false }
            return a.allSatisfy { pair in
                b.first { $0.key == pair.key }.map { pair.value.semanticallyEquals($0.value) } ?? false
            }
        case (.array(let a), .array(let b)):
            return a.count == b.count && zip(a, b).allSatisfy { $0.semanticallyEquals($1) }
        case (.number(let a), .number(let b)):
            return a == b || Double(a) == Double(b)
        default:
            return self == other
        }
    }

    // MARK: Parse

    public enum ParseError: Error, Equatable {
        case invalid(offset: Int)
        case tooDeep
    }

    public static func parse(_ data: Data) throws -> OrderedJSON {
        var parser = Parser(bytes: Array(data))
        parser.skipWhitespace()
        let value = try parser.value(depth: 0)
        parser.skipWhitespace()
        guard parser.index == parser.bytes.count else { throw ParseError.invalid(offset: parser.index) }
        return value
    }

    private struct Parser {
        let bytes: [UInt8]
        var index = 0

        mutating func skipWhitespace() {
            while index < bytes.count, [0x20, 0x09, 0x0A, 0x0D].contains(bytes[index]) { index += 1 }
        }

        mutating func value(depth: Int) throws -> OrderedJSON {
            guard depth < 64 else { throw ParseError.tooDeep }
            guard index < bytes.count else { throw ParseError.invalid(offset: index) }
            switch bytes[index] {
            case UInt8(ascii: "{"): return try object(depth: depth)
            case UInt8(ascii: "["): return try array(depth: depth)
            case UInt8(ascii: "\""): return .string(try string())
            case UInt8(ascii: "t"): try literal("true"); return .bool(true)
            case UInt8(ascii: "f"): try literal("false"); return .bool(false)
            case UInt8(ascii: "n"): try literal("null"); return .null
            default: return .number(try number())
            }
        }

        mutating func object(depth: Int) throws -> OrderedJSON {
            index += 1
            var pairs: [(key: String, value: OrderedJSON)] = []
            skipWhitespace()
            if index < bytes.count, bytes[index] == UInt8(ascii: "}") {
                index += 1
                return .object(pairs)
            }
            while true {
                skipWhitespace()
                guard index < bytes.count, bytes[index] == UInt8(ascii: "\"") else {
                    throw ParseError.invalid(offset: index)
                }
                let key = try string()
                skipWhitespace()
                try expect(":")
                skipWhitespace()
                pairs.append((key, try value(depth: depth + 1)))
                skipWhitespace()
                if try consumeSeparator(closing: "}") { return .object(pairs) }
            }
        }

        mutating func array(depth: Int) throws -> OrderedJSON {
            index += 1
            var items: [OrderedJSON] = []
            skipWhitespace()
            if index < bytes.count, bytes[index] == UInt8(ascii: "]") {
                index += 1
                return .array(items)
            }
            while true {
                skipWhitespace()
                items.append(try value(depth: depth + 1))
                skipWhitespace()
                if try consumeSeparator(closing: "]") { return .array(items) }
            }
        }

        /// Consumes `,` (returns false) or the closing bracket (returns true).
        mutating func consumeSeparator(closing: Character) throws -> Bool {
            guard index < bytes.count else { throw ParseError.invalid(offset: index) }
            if bytes[index] == UInt8(ascii: ",") {
                index += 1
                return false
            }
            if let ascii = closing.asciiValue, bytes[index] == ascii {
                index += 1
                return true
            }
            throw ParseError.invalid(offset: index)
        }

        mutating func expect(_ character: Character) throws {
            guard index < bytes.count, let ascii = character.asciiValue, bytes[index] == ascii else {
                throw ParseError.invalid(offset: index)
            }
            index += 1
        }

        mutating func literal(_ word: String) throws {
            let expected = Array(word.utf8)
            guard index + expected.count <= bytes.count, Array(bytes[index..<index + expected.count]) == expected else {
                throw ParseError.invalid(offset: index)
            }
            index += expected.count
        }

        mutating func number() throws -> String {
            let start = index
            while index < bytes.count, "+-0123456789.eE".utf8.contains(bytes[index]) { index += 1 }
            let text = String(bytes: bytes[start..<index], encoding: .utf8) ?? ""
            guard !text.isEmpty,
                text.range(of: #"^-?(0|[1-9]\d*)(\.\d+)?([eE][+-]?\d+)?$"#, options: .regularExpression) != nil
            else { throw ParseError.invalid(offset: start) }
            return text
        }

        mutating func string() throws -> String {
            // Delegate escape handling to Foundation on the exact token.
            let start = index
            index += 1
            while index < bytes.count {
                switch bytes[index] {
                case UInt8(ascii: "\\"): index += 2
                case UInt8(ascii: "\""):
                    index += 1
                    let token = Data(bytes[start..<index])
                    guard
                        let value = try? JSONSerialization.jsonObject(with: token, options: [.fragmentsAllowed])
                            as? String
                    else { throw ParseError.invalid(offset: start) }
                    return value
                case 0..<0x20: throw ParseError.invalid(offset: index)
                default: index += 1
                }
            }
            throw ParseError.invalid(offset: start)
        }
    }

    // MARK: Print

    /// Pretty-prints with 2-space indentation and a trailing newline.
    public func rendered() -> Data {
        var output = ""
        write(to: &output, indent: 0)
        output += "\n"
        return Data(output.utf8)
    }

    private func write(to output: inout String, indent: Int) {
        let pad = String(repeating: "  ", count: indent)
        let inner = String(repeating: "  ", count: indent + 1)
        switch self {
        case .object(let pairs):
            guard !pairs.isEmpty else { output += "{}"; return }
            output += "{\n"
            for (offset, pair) in pairs.enumerated() {
                output += inner + Self.quoted(pair.key) + ": "
                pair.value.write(to: &output, indent: indent + 1)
                output += offset == pairs.count - 1 ? "\n" : ",\n"
            }
            output += pad + "}"
        case .array(let items):
            guard !items.isEmpty else { output += "[]"; return }
            output += "[\n"
            for (offset, item) in items.enumerated() {
                output += inner
                item.write(to: &output, indent: indent + 1)
                output += offset == items.count - 1 ? "\n" : ",\n"
            }
            output += pad + "]"
        case .string(let value): output += Self.quoted(value)
        case .number(let value): output += value
        case .bool(let value): output += value ? "true" : "false"
        case .null: output += "null"
        }
    }

    static func quoted(_ value: String) -> String {
        var result = "\""
        for scalar in value.unicodeScalars {
            switch scalar {
            case "\"": result += "\\\""
            case "\\": result += "\\\\"
            case "\n": result += "\\n"
            case "\r": result += "\\r"
            case "\t": result += "\\t"
            case let control where control.value < 0x20: result += String(format: "\\u%04x", control.value)
            default: result.unicodeScalars.append(scalar)
            }
        }
        return result + "\""
    }
}
