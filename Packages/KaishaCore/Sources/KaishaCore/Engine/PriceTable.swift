import Foundation

/// Per-model prices (USD per million tokens) for API-equivalent cost estimates (FR-15).
/// Loaded from the bundled `PriceTable.json`, overridable by a user copy in Application Support.
public struct PriceTable: Sendable, Equatable {
    public struct Prices: Codable, Sendable, Equatable {
        public var input: Decimal
        public var output: Decimal
        public var cacheWrite5m: Decimal
        public var cacheWrite1h: Decimal
        public var cacheRead: Decimal
        public var fastMultiplier: Decimal?
    }

    public let version: Int
    public let updated: String?
    public let models: [String: Prices]

    private struct File: Decodable {
        let version: Int
        let updated: String?
        let models: [String: Prices]
    }

    public init(version: Int = 1, updated: String? = nil, models: [String: Prices]) {
        self.version = version
        self.updated = updated
        self.models = models
    }

    public static let empty = PriceTable(models: [:])

    /// Decodes a price table; returns nil for anything malformed (never crashes on user edits).
    public static func decode(_ data: Data) -> PriceTable? {
        guard let file = try? JSONDecoder().decode(File.self, from: data), file.version == 1 else { return nil }
        let valid = file.models.filter { key, prices in
            key.count <= 64
                && [prices.input, prices.output, prices.cacheWrite5m, prices.cacheWrite1h, prices.cacheRead]
                    .allSatisfy { $0 >= 0 && $0 < 10_000 }
        }
        return PriceTable(version: file.version, updated: file.updated, models: valid)
    }

    /// The user override (`<appSupport>/PriceTable.json`) if valid, else the bundled table.
    public static func load(bundled: URL?, appSupport: URL) -> PriceTable {
        let override = appSupport.appending(path: "PriceTable.json", directoryHint: .notDirectory)
        if let data = try? Data(contentsOf: override), let table = decode(data) { return table }
        if let bundled, let data = try? Data(contentsOf: bundled), let table = decode(data) { return table }
        Log.usage.error("No valid price table; costs will show as tokens only")
        return .empty
    }

    /// Prices for a transcript model id, tolerating date suffixes (`claude-opus-4-5-20251101`) and
    /// provider forms (`us.anthropic.claude-opus-4-8-v1:0`, `claude-opus-4-5@20251101`).
    public func prices(for model: String) -> Prices? {
        let id = Self.normalize(model)
        if let exact = models[id] { return exact }
        // Only a trailing date suffix may be dropped, so an unknown `claude-opus-5-7` never borrows `claude-opus-5`.
        let undated = Self.dropDate(id)
        return undated == id ? nil : models[undated]
    }

    /// The id a model is grouped under: normalized, without a trailing date, so `claude-haiku-4-5` and
    /// `claude-haiku-4-5-20251001` are one model.
    public static func canonicalId(_ model: String) -> String {
        dropDate(normalize(model))
    }

    /// Estimated cost in USD, or nil when the model is unknown.
    public func cost(of tokens: TokenCounts, model: String, fast: Bool = false) -> Decimal? {
        guard let prices = prices(for: model) else { return nil }
        let million = Decimal(1_000_000)
        var cost = Decimal(tokens.input) * prices.input
        cost += Decimal(tokens.output) * prices.output
        cost += Decimal(tokens.cacheWrite5m) * prices.cacheWrite5m
        cost += Decimal(tokens.cacheWrite1h) * prices.cacheWrite1h
        cost += Decimal(tokens.cacheRead) * prices.cacheRead
        cost /= million
        if fast { cost *= prices.fastMultiplier ?? 1 }
        return cost
    }

    static func normalize(_ model: String) -> String {
        var id = model.lowercased()
        if let range = id.range(of: "claude-") { id = String(id[range.lowerBound...]) }
        if let at = id.firstIndex(where: { $0 == "@" || $0 == ":" }) { id = String(id[..<at]) }
        if let version = id.range(of: #"-v\d+$"#, options: .regularExpression) { id.removeSubrange(version) }
        return id
    }

    /// Drops a trailing `-` + 8-digit date (`-20251001`); anything else is left as is.
    private static func dropDate(_ id: String) -> String {
        guard let dash = id.lastIndex(of: "-") else { return id }
        let suffix = id[id.index(after: dash)...]
        return suffix.count == 8 && suffix.allSatisfy(\.isASCIIDigit) ? String(id[..<dash]) : id
    }
}

extension Character {
    fileprivate var isASCIIDigit: Bool { isASCII && isNumber }
}
