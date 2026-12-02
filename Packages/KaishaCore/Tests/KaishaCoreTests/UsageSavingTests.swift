import Foundation
import Testing

@testable import KaishaCore

/// Saving the ledger and cursors, and rescanning after one of the old two files was lost: every
/// response counts once.
@Suite("Usage saving and rescans")
struct UsageSavingTests {
    static let path = "/t.jsonl"
    /// The tailer's window: 8 days back from `t0` (2026-11-16 17:26:40 UTC) is 2026-11-08 17:26:40.
    static let windowStart = Date.t0.plus(-192 * 3600)

    func batch(_ deltas: [UsageDelta], offset: UInt64? = nil) -> TranscriptTailer.Batch {
        var batch = TranscriptTailer.Batch()
        batch.deltas = deltas
        if let offset { batch.cursors[Self.path] = TranscriptCursor(inode: 1, offset: offset) }
        batch.caughtUp = true
        return batch
    }

    func encoded(_ value: some Encodable) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return try encoder.encode(value)
    }

    func files(in temp: TempDirectory) throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: temp.url.path).sorted()
    }

    // MARK: Rescans (the ledger)

    @Test(
        "a rescan counts each response once, whatever its date",
        arguments: [
            -240.0,  // 2026-11-06: before the window, kept
            -192,  // 2026-11-08 17:26, the window's start: its day is kept
            -191,  // 2026-11-08 18:26: same day, kept
            -180,  // 2026-11-09 05:26: the first day the rescan recounts in full
            -24, 0,
        ])
    func rescanCountsOnce(hours: Double) throws {
        let prices = try PriceTable.shipped()
        let response = delta("a", at: .t0.plus(hours * 3600))
        let date = UsageLedger.dayString(response.at, calendar: utc)
        var ledger = UsageLedger()
        ledger.apply(response, prices: prices, calendar: utc)
        ledger.resetWindow(since: Self.windowStart, calendar: utc)
        // The rescan reads the recently modified file again from its first byte.
        ledger.apply(response, prices: prices, calendar: utc)
        #expect(ledger.total(on: date).tokens.input == 1_000_000)
        #expect(ledger.sessions["s-000001"]?.totals.tokens.input == 1_000_000)
    }

    @Test("the day the window starts in keeps what files outside the rescan counted")
    func partialDay() throws {
        let prices = try PriceTable.shipped()
        // x is in a file last modified before the window starts (not read again); y in one modified after.
        let x = delta("x", at: .t0.plus(-193 * 3600))
        let y = delta("y", at: .t0.plus(-191 * 3600))
        var ledger = UsageLedger()
        ledger.apply(x, prices: prices, calendar: utc)
        ledger.apply(y, prices: prices, calendar: utc)
        ledger.resetWindow(since: Self.windowStart, calendar: utc)
        ledger.apply(y, prices: prices, calendar: utc)
        #expect(ledger.total(on: "2026-11-08").tokens.input == 2_000_000)
        #expect(ledger.keptBefore == "2026-11-09")
    }

    @Test("the kept days survive a save, so a later re-read still doesn't add to them")
    func keptDaysPersist() throws {
        let prices = try PriceTable.shipped()
        let old = delta("old", at: .t0.plus(-240 * 3600))
        var ledger = UsageLedger()
        ledger.apply(old, prices: prices, calendar: utc)
        ledger.resetWindow(since: Self.windowStart, calendar: utc)

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var reloaded = try decoder.decode(UsageLedger.self, from: try encoded(ledger))
        #expect(reloaded == ledger)
        // A transcript whose cursor went with the rescan is resumed later and read from the start.
        reloaded.apply(old, prices: prices, calendar: utc)
        #expect(reloaded.total(on: "2026-11-06").tokens.input == 1_000_000)
    }

    // MARK: Saving (the engine)

    @Test("ledger and cursors are saved in one file, so a crash rereads exactly what wasn't saved")
    func crashBetweenSaves() async throws {
        let temp = try TempDirectory()
        let prices = try PriceTable.shipped()
        let engine = UsageEngine(appSupport: temp.url, prices: prices, calendar: utc, flushInterval: 10, now: .t0)
        await engine.apply(batch([delta("a")], offset: 42), now: .t0)  // saved: the first save is immediate
        await engine.apply(batch([delta("b")], offset: 84), now: .t0.plus(1))  // not saved yet
        #expect(try files(in: temp) == ["usage.json"])

        // Crash: no final save. The relaunch resumes from what was saved together.
        let reloaded = UsageEngine(appSupport: temp.url, prices: prices, calendar: utc, now: .t0.plus(2))
        #expect(reloaded.initialCursors[Self.path]?.offset == 42)
        #expect(await reloaded.summary(now: .t0.plus(2)).today.tokens.input == 1_000_000)
        await reloaded.apply(batch([delta("b")], offset: 84), now: .t0.plus(3))
        #expect(await reloaded.summary(now: .t0.plus(3)).today.tokens.input == 2_000_000)
    }

    @Test("the old two files are read once and replaced by usage.json")
    func migration() async throws {
        let temp = try TempDirectory()
        let prices = try PriceTable.shipped()
        var ledger = UsageLedger()
        ledger.apply(delta("a"), prices: prices, calendar: utc)
        try temp.write(try encoded(ledger), to: "usage-ledger.json")
        try temp.write(try encoded([Self.path: TranscriptCursor(inode: 1, offset: 42)]), to: "cursors.json")

        let engine = UsageEngine(appSupport: temp.url, prices: prices, calendar: utc, now: .t0)
        #expect(engine.initialCursors[Self.path]?.offset == 42)
        #expect(await engine.summary(now: .t0).today.costUSD == 4)
        await engine.flush(now: .t0)  // nothing new was read, but the migration still saves
        #expect(try files(in: temp) == ["usage.json"])

        let reloaded = UsageEngine(appSupport: temp.url, prices: prices, calendar: utc, now: .t0)
        #expect(reloaded.initialCursors[Self.path]?.offset == 42)
        #expect(await reloaded.summary(now: .t0).today.costUSD == 4)
    }

    @Test(
        "losing one of the old two files rescans the window, counting each response once",
        arguments: [
            ("cursors.json", false), ("cursors.json", true), ("usage-ledger.json", false),
            ("usage-ledger.json", true),
        ])
    func lostOldFile(lost: String, corrupt: Bool) async throws {
        let temp = try TempDirectory()
        let prices = try PriceTable.shipped()
        // "old" is dated before the window but sits in a transcript modified since, so the rescan reads it.
        let old = delta("old", at: .t0.plus(-240 * 3600))
        let new = delta("new", at: .t0)
        var ledger = UsageLedger()
        ledger.apply(old, prices: prices, calendar: utc)
        ledger.apply(new, prices: prices, calendar: utc)
        try temp.write(try encoded(ledger), to: "usage-ledger.json")
        try temp.write(try encoded([Self.path: TranscriptCursor(inode: 1, offset: 999)]), to: "cursors.json")
        if corrupt {
            try temp.write(Data("{".utf8), to: lost)
        } else {
            try FileManager.default.removeItem(at: temp.url.appending(path: lost))
        }

        let engine = UsageEngine(appSupport: temp.url, prices: prices, calendar: utc, now: .t0)
        #expect(engine.initialCursors.isEmpty)
        await engine.apply(batch([old, new], offset: 999), now: .t0)

        #expect(await engine.day("2026-11-06").total.tokens.input == 1_000_000)
        #expect(await engine.summary(now: .t0).today.tokens.input == 1_000_000)
        #expect(await engine.summary(now: .t0).bySession["s-000001"]?.totals.tokens.input == 2_000_000)
        #expect(try files(in: temp) == ["usage.json"])
    }
}
