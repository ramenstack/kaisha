import Foundation
import Testing

@testable import KaishaCore

@Suite("Prompt cache")
struct PromptCacheTests {
    static let ten = "2026-11-16T10:00:00.000Z"

    static func date(_ value: String) -> Date { TranscriptRecord.parseDate(value) ?? .distantPast }

    /// Folds lines into a tracker the way the tailer does and returns the session's cache.
    static func cache(_ lines: [String]) -> PromptCache? {
        var tracker = TranscriptSessionTracker(rootId: ClaudeRoot.defaultId, sessionId: "s")
        for line in lines {
            if let record = TranscriptRecord.parse(Data(line.utf8)) { tracker.apply(record) }
        }
        return tracker.info.promptCache
    }

    struct TTLCase: Sendable, CustomTestStringConvertible {
        let write: Int
        let write1h: Int?
        let read: Int
        let ttl: TimeInterval?
        var testDescription: String {
            "write \(write) (1h \(write1h.map(String.init) ?? "–")), read \(read) → \(ttl ?? -1)"
        }
    }

    @Test(
        "the TTL comes from the response's cache writes",
        arguments: [
            TTLCase(write: 500, write1h: 500, read: 0, ttl: PromptCache.oneHour),
            TTLCase(write: 500, write1h: 0, read: 0, ttl: PromptCache.fiveMinutes),
            TTLCase(write: 500, write1h: nil, read: 0, ttl: PromptCache.fiveMinutes),  // no breakdown
            TTLCase(write: 500, write1h: 300, read: 0, ttl: PromptCache.fiveMinutes),  // mixed: cautious
            TTLCase(write: 0, write1h: nil, read: 900, ttl: PromptCache.fiveMinutes),  // read only, TTL unknown
            TTLCase(write: 0, write1h: nil, read: 0, ttl: nil),  // no cache use at all
        ])
    func ttl(_ row: TTLCase) {
        let cache = Self.cache([
            Line.prompt(),
            Line.assistant(id: "msg_1", cacheWrite: row.write, cacheWrite1h: row.write1h, cacheRead: row.read),
        ])
        #expect(cache?.ttl == row.ttl)
    }

    @Test("a response refreshes the cache when its request went out: right after the user line before it")
    func anchor() throws {
        let cache = try #require(
            Self.cache([
                Line.prompt(at: "2026-11-16T09:59:00.000Z"),
                Line.assistant(
                    id: "msg_1", cacheWrite: 500, cacheWrite1h: 500, tools: [("toolu_1", "Bash")], at: Self.ten),
                // Same response, later blocks, with a streamed tool's result in between: no change.
                Line.toolResult("toolu_1", at: "2026-11-16T10:00:20.000Z"),
                Line.assistant(id: "msg_1", cacheWrite: 500, cacheWrite1h: 500, at: "2026-11-16T10:00:30.000Z"),
            ]))
        #expect(cache.refreshedAt == Self.date("2026-11-16T09:59:00.000Z"))
        #expect(cache.ttl == PromptCache.oneHour)
        #expect(cache.expiresAt == Self.date("2026-11-16T10:59:00.000Z"))
    }

    @Test("the next response moves it; a read-only one keeps the 1-hour TTL; one with no cache use doesn't")
    func laterResponses() throws {
        let start = [
            Line.prompt(),
            Line.assistant(id: "msg_1", cacheWrite: 500, cacheWrite1h: 500, tools: [("toolu_1", "Read")], at: Self.ten),
            Line.toolResult("toolu_1", at: "2026-11-16T10:00:05.000Z"),
            Line.assistant(id: "msg_2", cacheRead: 900, at: "2026-11-16T10:00:09.000Z"),
        ]
        let read = try #require(Self.cache(start))
        #expect(read == PromptCache(refreshedAt: Self.date("2026-11-16T10:00:05.000Z"), ttl: PromptCache.oneHour))

        let unused = Self.cache(
            start + [
                Line.prompt(at: "2026-11-16T10:30:00.000Z"),
                Line.assistant(id: "msg_3", at: "2026-11-16T10:30:04.000Z"),
            ])
        #expect(unused == read)
    }

    @Test("subagent (sidechain) responses don't refresh the main session's cache")
    func sidechain() throws {
        let cache = try #require(
            Self.cache([
                Line.prompt(),
                Line.assistant(id: "msg_1", cacheWrite: 500, cacheWrite1h: 500, at: Self.ten),
                Line.toolResult("toolu_9", at: "2026-11-16T10:20:00.000Z", sidechain: true),
                Line.assistant(
                    id: "msg_9", cacheWrite: 500, cacheWrite1h: 0, sidechain: true, at: "2026-11-16T10:20:05.000Z"),
            ]))
        #expect(cache == PromptCache(refreshedAt: Self.date("2026-11-16T09:59:00.000Z"), ttl: PromptCache.oneHour))
    }

    @Test("read from mid-file with no user line before it, the response's first line stands in")
    func noUserLine() {
        let cache = Self.cache([Line.assistant(id: "msg_1", cacheRead: 900, at: Self.ten)])
        #expect(cache == PromptCache(refreshedAt: Self.date(Self.ten), ttl: PromptCache.fiveMinutes))
    }
}

@Suite("Cache countdown")
struct CacheCountdownTests {
    struct Row: Sendable, CustomTestStringConvertible {
        let ttl: TimeInterval
        let left: TimeInterval
        let text: String
        let level: CacheCountdown.Level
        var testDescription: String { "ttl \(Int(ttl)), \(left) s left → \(text)" }
    }

    @Test(
        "text and level",
        arguments: [
            Row(ttl: 3600, left: 3600, text: "Prompt cache: 60 min left", level: .warm),
            Row(ttl: 3600, left: 3090, text: "Prompt cache: 52 min left", level: .warm),
            Row(ttl: 3600, left: 301, text: "Prompt cache: 6 min left", level: .warm),
            Row(ttl: 3600, left: 300, text: "Prompt cache: 5 min left", level: .endingSoon),
            Row(ttl: 3600, left: 60, text: "Prompt cache: 1 min left", level: .endingSoon),
            Row(ttl: 3600, left: 59.2, text: "Prompt cache: 1 min left", level: .endingSoon),
            Row(ttl: 3600, left: 42, text: "Prompt cache: 42 s left", level: .endingSoon),
            Row(ttl: 3600, left: 0.4, text: "Prompt cache: 1 s left", level: .endingSoon),
            Row(ttl: 3600, left: 0, text: "Prompt cache: cold", level: .cold),
            Row(ttl: 3600, left: -90, text: "Prompt cache: cold", level: .cold),
            Row(ttl: 300, left: 61, text: "Prompt cache: 2 min left", level: .warm),
            Row(ttl: 300, left: 60, text: "Prompt cache: 1 min left", level: .endingSoon),
        ])
    func make(_ row: Row) {
        let cache = PromptCache(refreshedAt: .t0, ttl: row.ttl)
        let countdown = CacheCountdown.make(cache, now: cache.expiresAt.addingTimeInterval(-row.left))
        #expect(countdown == CacheCountdown(level: row.level, text: row.text))
    }

    @Test("ticks once a minute, then once a second, exactly where the line changes", arguments: [3600.0, 300.0])
    func ticks(ttl: TimeInterval) throws {
        let cache = PromptCache(refreshedAt: .t0, ttl: ttl)
        var ticks: [Date] = []
        var now = cache.refreshedAt
        while let next = CacheCountdown.nextChange(after: now, cache: cache) {
            #expect(next > now)
            ticks.append(next)
            now = next
            try #require(ticks.count < 500)
        }
        let minutes = Int(ttl / 60)
        #expect(ticks.count == (minutes - 1) + 60)
        #expect(ticks.last == cache.expiresAt)
        // The line changes at each tick and holds still in between.
        var previous = cache.refreshedAt
        for tick in ticks {
            let before = CacheCountdown.make(cache, now: tick.addingTimeInterval(-0.01))
            #expect(CacheCountdown.make(cache, now: previous.addingTimeInterval(0.01)) == before)
            #expect(CacheCountdown.make(cache, now: tick) != before)
            previous = tick
        }
        #expect(CacheCountdown.nextChange(after: cache.expiresAt, cache: cache) == nil)
    }
}
