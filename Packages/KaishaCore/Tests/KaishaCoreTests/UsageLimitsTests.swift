import Foundation
import Testing

@testable import KaishaCore

/// Regression tests for the expense slip's limits on what a transcript line can claim: counts near the
/// 64-bit limit used to trap (on every launch, since the cursor is saved only after a batch), and a
/// response dated in the future used to count on that future day.
@Suite("Huge token counts")
struct HugeCountTests {
    let sessionId = "11111111-1111-4111-8111-111111111111"

    @Test(
        "each usage field is capped per response",
        arguments: [
            (Int(Int64.max), 1_000_000_000), (Int(Int64.max) - 1, 1_000_000_000), (1_000_000_001, 1_000_000_000),
            (1_000_000_000, 1_000_000_000), (987_654, 987_654), (0, 0),
        ] as [(Int, Int64)])
    func capped(count: Int, expected: Int64) throws {
        let line = Line.assistant(
            id: "m", input: count, output: count, cacheWrite: count, cacheWrite1h: count, cacheRead: count)
        let usage = try #require(TranscriptRecord.parse(Data(line.utf8))?.usage)
        #expect(
            usage == TokenCounts(input: expected, output: expected, cacheWrite1h: expected, cacheRead: expected))
        #expect(TranscriptRecord.maxTokenCount == 1_000_000_000)
    }

    @Test("a count past the 64-bit range reads as 0, like any count that isn't a 64-bit number")
    func pastInt64() throws {
        let line =
            #"{"type":"assistant","message":{"id":"m","usage":{"input_tokens":99999999999999999999,"output_tokens":5}}}"#
        let usage = try #require(TranscriptRecord.parse(Data(line.utf8))?.usage)
        #expect(usage == TokenCounts(output: 5))
    }

    @Test("a transcript of Int64.max counts is read and totalled without trapping")
    func endToEnd() async throws {
        let temp = try TempDirectory()
        let huge = Int(Int64.max)
        let lines = ["a", "b", "c"].map {
            Line.assistant(id: $0, input: huge, output: huge, cacheWrite: huge, cacheRead: huge)
        }
        try temp.write(Data((lines.joined(separator: "\n") + "\n").utf8), to: "projects/p/\(sessionId).jsonl")
        let tailer = TranscriptTailer(roots: [ClaudeRoot.make(path: temp.url, isDefault: true)], cursors: [:])
        let batch = try #require(await tailer.tick(now: Date()))
        #expect(batch.deltas.count == 3)

        var ledger = UsageLedger()
        for delta in batch.deltas { ledger.apply(delta, prices: try PriceTable.shipped(), calendar: utc) }
        let session = try #require(ledger.sessions[sessionId])
        #expect(session.totals.tokens.input == 3_000_000_000)
        #expect(session.totals.tokens.total == 12_000_000_000)
    }
}

@Suite("Saturating token sums")
struct SaturatingSumTests {
    struct Sum: Sendable, CustomTestStringConvertible {
        let lhs: Int64
        let rhs: Int64
        let expected: Int64
        var testDescription: String { "\(lhs) + \(rhs) = \(expected)" }
    }

    @Test(
        "sums pin to the 64-bit limit instead of trapping",
        arguments: [
            Sum(lhs: .max, rhs: 1, expected: .max), Sum(lhs: .max, rhs: .max, expected: .max),
            Sum(lhs: .max - 1, rhs: 1, expected: .max), Sum(lhs: .max - 2, rhs: 1, expected: .max - 1),
            Sum(lhs: 5, rhs: 7, expected: 12), Sum(lhs: 0, rhs: 0, expected: 0),
        ])
    func tokenCounts(_ sum: Sum) {
        #expect(sum.lhs.saturatingAdd(sum.rhs) == sum.expected)
        let all = { (n: Int64) in TokenCounts(input: n, output: n, cacheWrite5m: n, cacheWrite1h: n, cacheRead: n) }
        #expect(all(sum.lhs) + all(sum.rhs) == all(sum.expected))
    }

    @Test("negative sums pin to the lower limit")
    func negative() {
        #expect(Int64.min.saturatingAdd(-1) == .min)
        #expect(Int64(-5).saturatingAdd(3) == -2)
    }

    @Test("totals already at the limit (say, from a hand-edited usage.json) keep adding without trapping")
    func totalsAtLimit() throws {
        let full = TokenCounts(input: .max, output: .max, cacheWrite5m: .max, cacheWrite1h: .max, cacheRead: .max)
        #expect(full.cacheWrite == .max)
        #expect(full.total == .max)
        #expect(!full.isZero)

        var totals = UsageTotals(tokens: full, costUSD: 1, unpricedTokens: .max)
        totals.add(TokenCounts(input: 10), cost: nil)
        totals.add(TokenCounts(output: 10), cost: 2)
        totals.add(UsageTotals(tokens: full, costUSD: 3, unpricedTokens: .max))
        #expect(totals.tokens == full)
        #expect(totals.unpricedTokens == .max)
        #expect(totals.costUSD == 6)
    }
}

@Suite("Future-dated responses")
struct FutureDateTests {
    struct Case: Sendable, CustomTestStringConvertible {
        let name: String
        /// The line's timestamp, in seconds after the file's last change; nil for a line without one.
        let offset: TimeInterval?
        /// The date the response should count on, in seconds after the file's last change.
        let expected: TimeInterval
        var testDescription: String { name }
    }

    /// The CLI's own timestamp format, `2026-12-02T10:00:00.000Z`.
    static func iso(_ date: Date) -> String {
        Date.ISO8601FormatStyle(includingFractionalSeconds: true).format(date)
    }

    static let cases: [Case] = [
        Case(name: "dated before the file's last change: its own date", offset: -7200, expected: -7200),
        Case(name: "dated at the file's last change: its own date", offset: 0, expected: 0),
        Case(name: "dated after the file's last change: the file's date", offset: 1800, expected: 0),
        Case(name: "dated 3 days in the future: the file's date", offset: 3 * 24 * 3600, expected: 0),
        Case(name: "no timestamp: the file's date", offset: nil, expected: 0),
    ]

    @Test("a response never counts after its file's last change", arguments: cases)
    func clamped(_ testCase: Case) async throws {
        let temp = try TempDirectory()
        let path = "projects/p/11111111-1111-4111-8111-111111111111.jsonl"
        // Whole seconds, so the date survives the round trip through the file system and ISO 8601.
        let modified = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 - 3600).rounded(.down))
        let stamp = testCase.offset.map { Self.iso(modified.addingTimeInterval($0)) } ?? "not a date"
        let line = Line.assistant(id: "m", at: stamp)
        // The line's own date parses, so a case can't pass by falling back to the file's date.
        #expect(TranscriptRecord.parse(Data(line.utf8))?.at == testCase.offset.map { modified.addingTimeInterval($0) })
        try temp.write(Data((line + "\n").utf8), to: path)
        try FileManager.default.setAttributes(
            [.modificationDate: modified], ofItemAtPath: temp.url.appending(path: path).path)

        let tailer = TranscriptTailer(roots: [ClaudeRoot.make(path: temp.url, isDefault: true)], cursors: [:])
        let batch = try #require(await tailer.tick(now: Date()))
        #expect(batch.deltas.map(\.at) == [modified.addingTimeInterval(testCase.expected)])
    }

    @Test("a response dated days ahead counts today, not on its future day")
    func countsToday() async throws {
        // "Now" is the file's last change, so the test can't straddle midnight.
        let now = Date(timeIntervalSince1970: (Date().timeIntervalSince1970 - 60).rounded(.down))
        let future = now.addingTimeInterval(3 * 24 * 3600)
        let line = Line.assistant(id: "m", input: 1_000_000, at: Self.iso(future))
        #expect(TranscriptRecord.parse(Data(line.utf8))?.at == future)
        let temp = try TempDirectory()
        let path = "projects/p/11111111-1111-4111-8111-111111111111.jsonl"
        try temp.write(Data((line + "\n").utf8), to: path)
        try FileManager.default.setAttributes(
            [.modificationDate: now], ofItemAtPath: temp.url.appending(path: path).path)
        let tailer = TranscriptTailer(roots: [ClaudeRoot.make(path: temp.url, isDefault: true)], cursors: [:])
        let batch = try #require(await tailer.tick(now: now))

        var ledger = UsageLedger()
        for delta in batch.deltas { ledger.apply(delta, prices: try PriceTable.shipped(), calendar: utc) }
        let summary = ledger.summary(now: now, calendar: utc, isComplete: true)
        #expect(summary.today.tokens.input == 1_000_000)
        #expect(ledger.days.keys.map(\.date) == [UsageLedger.dayString(now, calendar: utc)])
    }

    @Test("an unreadable modification date leaves the timestamp alone")
    func unknownModifiedAt() {
        let stamp = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(TranscriptTailer.responseDate(stamp, modifiedAt: .distantPast) == stamp)
        #expect(TranscriptTailer.responseDate(nil, modifiedAt: .distantPast) == .distantPast)
        #expect(
            TranscriptTailer.responseDate(stamp, modifiedAt: stamp.addingTimeInterval(-1))
                == stamp.addingTimeInterval(-1))
    }
}
