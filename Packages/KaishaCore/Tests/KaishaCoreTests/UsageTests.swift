import Foundation
import Testing

@testable import KaishaCore

extension PriceTable {
    /// The table that ships in the app bundle (`App/Resources/PriceTable.json`).
    static func shipped() throws -> PriceTable {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "App/Resources/PriceTable.json")
        return try #require(PriceTable.decode(try Data(contentsOf: url)))
    }
}

let utc: Calendar = {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
    return calendar
}()

func delta(
    _ key: String, model: String = "claude-opus-5-5", session: String = "s-000001", at: Date = .t0,
    tokens: TokenCounts = TokenCounts(input: 1_000_000), sidechain: Bool = false, fast: Bool = false
) -> UsageDelta {
    UsageDelta(
        rootId: ClaudeRoot.defaultId, sessionId: session, messageKey: key, model: model, at: at, isSidechain: sidechain,
        isFast: fast, tokens: tokens)
}

@Suite("Price table")
struct PriceTableTests {
    @Test("the shipped table decodes and prices every current model")
    func shipped() throws {
        let table = try PriceTable.shipped()
        for model in [
            "claude-fable-5-2", "claude-opus-5-5", "claude-sonnet-5-5", "claude-haiku-5-5", "claude-opus-4-8",
        ] {
            #expect(table.prices(for: model) != nil, "missing \(model)")
        }
    }

    @Test(
        "model ids resolve with date suffixes and provider prefixes",
        arguments: [
            ("claude-opus-5-5", "claude-opus-5-5"), ("claude-opus-4-5-20251101", "claude-opus-4-5"),
            ("us.anthropic.claude-opus-4-8-v1:0", "claude-opus-4-8"), ("claude-opus-4-5@20251101", "claude-opus-4-5"),
            ("CLAUDE-SONNET-5-5", "claude-sonnet-5-5"),
        ])
    func resolves(model: String, expected: String) throws {
        let table = try PriceTable.shipped()
        #expect(table.prices(for: model) == table.models[expected])
    }

    @Test("an unknown model never borrows a sibling's price")
    func unknown() throws {
        let table = try PriceTable.shipped()
        #expect(table.prices(for: "claude-opus-5-7") == nil)
        #expect(table.prices(for: "gpt-9") == nil)
        #expect(table.cost(of: TokenCounts(input: 5), model: "claude-opus-5-7") == nil)
    }

    @Test("cost math: input, output, both cache-write TTLs, cache reads, fast mode")
    func costMath() throws {
        let table = try PriceTable.shipped()
        let tokens = TokenCounts(
            input: 1_000_000, output: 1_000_000, cacheWrite5m: 1_000_000, cacheWrite1h: 1_000_000, cacheRead: 1_000_000)
        // Opus 5.5: 4 + 20 + 5 + 8 + 0.2
        #expect(table.cost(of: tokens, model: "claude-opus-5-5") == Decimal(string: "37.2"))
        #expect(table.cost(of: tokens, model: "claude-opus-5-5", fast: true) == Decimal(string: "74.4"))
        // No fast multiplier listed → standard price.
        #expect(
            table.cost(of: TokenCounts(output: 1000), model: "claude-sonnet-5-5", fast: true) == Decimal(string: "0.01")
        )
    }

    @Test("malformed or hostile tables are rejected or filtered")
    func malformed() {
        #expect(PriceTable.decode(Data("nope".utf8)) == nil)
        #expect(PriceTable.decode(Data(#"{"version":2,"models":{}}"#.utf8)) == nil)
        let negative =
            #"{"version":1,"models":{"m":{"input":-1,"output":1,"cacheWrite5m":1,"cacheWrite1h":1,"cacheRead":1}}}"#
        #expect(PriceTable.decode(Data(negative.utf8))?.models.isEmpty == true)
    }

    @Test("a user override in Application Support wins over the bundled table")
    func override() throws {
        let temp = try TempDirectory()
        let custom =
            #"{"version":1,"models":{"x":{"input":1,"output":2,"cacheWrite5m":1,"cacheWrite1h":1,"cacheRead":1}}}"#
        try temp.write(Data(custom.utf8), to: "PriceTable.json")
        let table = PriceTable.load(bundled: nil, appSupport: temp.url)
        #expect(table.models.keys.sorted() == ["x"])
        #expect(PriceTable.load(bundled: nil, appSupport: temp.url.appending(path: "none")) == .empty)
    }
}

@Suite("Usage ledger")
struct UsageLedgerTests {
    @Test("today, 7 days and per-model totals with costs")
    func aggregates() throws {
        let prices = try PriceTable.shipped()
        var ledger = UsageLedger()
        ledger.apply(delta("a", at: .t0), prices: prices, calendar: utc)
        ledger.apply(delta("b", model: "claude-sonnet-5-5", at: .t0), prices: prices, calendar: utc)
        ledger.apply(delta("c", at: .t0.plus(-3 * 86400)), prices: prices, calendar: utc)
        ledger.apply(delta("d", at: .t0.plus(-10 * 86400)), prices: prices, calendar: utc)

        let summary = ledger.summary(now: .t0, calendar: utc, isComplete: true)
        #expect(summary.today.tokens.input == 2_000_000)
        #expect(summary.today.costUSD == 6)  // 4 (opus 5.5) + 2 (sonnet 5.5)
        #expect(summary.last7Days.tokens.input == 3_000_000)
        #expect(summary.last7Days.costUSD == 10)
        #expect(summary.byModel.map(\.model) == ["claude-opus-5-5", "claude-sonnet-5-5"])
        #expect(summary.bySession["s-000001"]?.totals.tokens.input == 4_000_000)
    }

    @Test("unknown models count tokens but no cost")
    func unpriced() throws {
        var ledger = UsageLedger()
        ledger.apply(delta("a", model: "mystery-1"), prices: try PriceTable.shipped(), calendar: utc)
        let summary = ledger.summary(now: .t0, calendar: utc, isComplete: true)
        #expect(summary.today.costUSD == 0)
        #expect(summary.today.unpricedTokens == 1_000_000)
    }

    @Test("days are local calendar days")
    func localDays() {
        var tokyo = Calendar(identifier: .gregorian)
        tokyo.timeZone = TimeZone(identifier: "Asia/Tokyo") ?? .gmt
        let lateUTC = Date(timeIntervalSince1970: 1_794_869_000)  // 2026-11-16 23:23 UTC
        #expect(UsageLedger.dayString(lateUTC, calendar: utc) == "2026-11-16")
        #expect(UsageLedger.dayString(lateUTC, calendar: tokyo) == "2026-11-17")
    }

    @Test("retention: days past 400 and stale sessions are pruned")
    func prune() throws {
        var ledger = UsageLedger()
        let prices = try PriceTable.shipped()
        ledger.apply(delta("old", session: "s-old-001", at: .t0.plus(-401 * 86400)), prices: prices, calendar: utc)
        ledger.apply(delta("new", at: .t0), prices: prices, calendar: utc)
        ledger.prune(now: .t0, calendar: utc)
        #expect(ledger.days.count == 1)
        #expect(ledger.sessions.keys.sorted() == ["s-000001"])
    }

    @Test("status line cost overrides the transcript estimate for that session")
    func statusLineCost() throws {
        var ledger = UsageLedger()
        ledger.apply(delta("a"), prices: try PriceTable.shipped(), calendar: utc)
        ledger.setStatusLineCost(sessionId: "s-000001", usd: Decimal(string: "1.25") ?? 0, at: .t0)
        #expect(ledger.sessions["s-000001"]?.displayCostUSD == Decimal(string: "1.25"))
    }

    @Test("round-trips through JSON")
    func codable() throws {
        var ledger = UsageLedger()
        ledger.apply(delta("a"), prices: try PriceTable.shipped(), calendar: utc)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(UsageLedger.self, from: try encoder.encode(ledger))
        #expect(decoded == ledger)
    }
}

@Suite("Usage engine")
struct UsageEngineTests {
    func batch(_ deltas: [UsageDelta], cursor: (String, TranscriptCursor)? = nil) -> TranscriptTailer.Batch {
        var batch = TranscriptTailer.Batch()
        batch.deltas = deltas
        if let cursor { batch.cursors[cursor.0] = cursor.1 }
        batch.caughtUp = true
        return batch
    }

    @Test("persists ledger and cursors together (0600) and reloads them")
    func persistence() async throws {
        let temp = try TempDirectory()
        let engine = UsageEngine(appSupport: temp.url, prices: try PriceTable.shipped(), calendar: utc, now: .t0)
        await engine.apply(batch([delta("a")], cursor: ("/t.jsonl", TranscriptCursor(inode: 1, offset: 42))), now: .t0)
        await engine.flush(now: .t0, force: true)

        let attributes = try FileManager.default.attributesOfItem(
            atPath: temp.url.appending(path: "usage-ledger.json").path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)

        let reloaded = UsageEngine(appSupport: temp.url, prices: try PriceTable.shipped(), calendar: utc, now: .t0)
        #expect(reloaded.initialCursors["/t.jsonl"]?.offset == 42)
        let summary = await reloaded.summary(now: .t0)
        #expect(summary.today.costUSD == 4)
        #expect(summary.isComplete == false)  // until the tailer reports again
    }

    @Test("lost cursors trigger a rescan of the window instead of double counting")
    func resync() async throws {
        let temp = try TempDirectory()
        let engine = UsageEngine(appSupport: temp.url, prices: try PriceTable.shipped(), calendar: utc, now: .t0)
        await engine.apply(batch([delta("a")], cursor: ("/t.jsonl", TranscriptCursor(inode: 1, offset: 42))), now: .t0)
        await engine.flush(now: .t0, force: true)
        try FileManager.default.removeItem(at: temp.url.appending(path: "cursors.json"))

        let reloaded = UsageEngine(appSupport: temp.url, prices: try PriceTable.shipped(), calendar: utc, now: .t0)
        #expect(reloaded.initialCursors.isEmpty)
        #expect(await reloaded.summary(now: .t0).today.tokens.isZero)
    }
}
