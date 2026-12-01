import Foundation
import Testing

@testable import KaishaCore

/// Builds compact transcript JSONL lines like the agent CLI writes them.
enum Line {
    static func assistant(
        id: String, request: String = "req_1", model: String = "claude-opus-5-5", input: Int = 10, output: Int = 100,
        cacheWrite: Int = 0, cacheWrite1h: Int? = nil, cacheRead: Int = 0, tools: [(String, String)] = [],
        session: String = "11111111-1111-4111-8111-111111111111", sidechain: Bool = false,
        at: String = "2026-11-16T10:00:00.000Z", branch: String? = "feature/x", speed: String? = nil
    ) -> String {
        var usage: [String: Any] = [
            "input_tokens": input, "output_tokens": output, "cache_creation_input_tokens": cacheWrite,
            "cache_read_input_tokens": cacheRead,
        ]
        if let cacheWrite1h {
            usage["cache_creation"] = [
                "ephemeral_5m_input_tokens": cacheWrite - cacheWrite1h, "ephemeral_1h_input_tokens": cacheWrite1h,
            ]
        }
        if let speed { usage["speed"] = speed }
        var content: [[String: Any]] = tools.map {
            ["type": "tool_use", "id": $0.0, "name": $0.1, "input": ["secret": "x"]]
        }
        if content.isEmpty { content = [["type": "text", "text": "SECRET-TEXT"]] }
        var object: [String: Any] = [
            "type": "assistant", "sessionId": session, "timestamp": at, "isSidechain": sidechain, "requestId": request,
            "message": ["id": id, "model": model, "role": "assistant", "usage": usage, "content": content],
        ]
        if let branch { object["gitBranch"] = branch }
        return json(object)
    }

    static func toolResult(
        _ toolUseId: String, session: String = "11111111-1111-4111-8111-111111111111",
        at: String = "2026-11-16T10:00:05.000Z", sidechain: Bool = false
    ) -> String {
        json([
            "type": "user", "sessionId": session, "timestamp": at, "isSidechain": sidechain,
            "message": [
                "role": "user", "content": [["type": "tool_result", "tool_use_id": toolUseId, "content": "OUT"]],
            ],
        ])
    }

    static func prompt(
        session: String = "11111111-1111-4111-8111-111111111111", at: String = "2026-11-16T09:59:00.000Z"
    ) -> String {
        json([
            "type": "user", "sessionId": session, "timestamp": at,
            "message": ["role": "user", "content": "SECRET PROMPT"],
        ])
    }

    static func json(_ object: [String: Any]) -> String {
        let data = (try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])) ?? Data()
        return String(bytes: data, encoding: .utf8) ?? ""
    }
}

@Suite("Transcript records")
struct TranscriptRecordTests {
    @Test("assistant lines yield usage, model, branch and tool uses — never text")
    func assistant() throws {
        let line = Line.assistant(
            id: "msg_1", input: 3, output: 40, cacheWrite: 1000, cacheWrite1h: 600, cacheRead: 5000,
            tools: [("toolu_1", "Edit")])
        let record = try #require(TranscriptRecord.parse(Data(line.utf8)))
        #expect(record.kind == .assistant)
        #expect(record.messageKey == "msg_1|req_1")
        #expect(record.model == "claude-opus-5-5")
        #expect(record.gitBranch == "feature/x")
        #expect(
            record.usage == TokenCounts(input: 3, output: 40, cacheWrite5m: 400, cacheWrite1h: 600, cacheRead: 5000))
        #expect(record.toolUses == [.init(id: "toolu_1", name: "Edit")])
        #expect(!String(describing: record).contains("SECRET"))
    }

    @Test("without a TTL breakdown, cache writes count as 5-minute writes")
    func noBreakdown() throws {
        let record = try #require(TranscriptRecord.parse(Data(Line.assistant(id: "m", cacheWrite: 70).utf8)))
        #expect(record.usage?.cacheWrite5m == 70)
        #expect(record.usage?.cacheWrite1h == 0)
    }

    @Test("user lines yield tool_result ids; plain-string prompts are ignored")
    func user() throws {
        let result = try #require(TranscriptRecord.parse(Data(Line.toolResult("toolu_9").utf8)))
        #expect(result.kind == .user)
        #expect(result.toolResultIds == ["toolu_9"])
        let prompt = try #require(TranscriptRecord.parse(Data(Line.prompt().utf8)))
        #expect(prompt.toolResultIds.isEmpty)
        #expect(!String(describing: prompt).contains("SECRET"))
    }

    @Test(
        "malformed or hostile lines never crash",
        arguments: [
            "not json", "[1,2]", "{}", #"{"type":"assistant","message":"x"}"#,
            #"{"type":"assistant","message":{"id":7,"usage":{"input_tokens":"many"},"content":"hi"}}"#,
            #"{"type":"assistant","sessionId":"../../etc","message":{"id":"m","usage":{"input_tokens":-5}}}"#,
        ])
    func hostile(line: String) {
        let record = TranscriptRecord.parse(Data(line.utf8))
        #expect((record?.usage?.input ?? 0) >= 0)
        #expect(record?.sessionId == nil)
    }

    @Test("synthetic messages carry no model")
    func synthetic() throws {
        let record = try #require(TranscriptRecord.parse(Data(Line.assistant(id: "m", model: "<synthetic>").utf8)))
        #expect(record.model == nil)
    }

    @Test("fast-mode usage is flagged")
    func fast() throws {
        let record = try #require(TranscriptRecord.parse(Data(Line.assistant(id: "m", speed: "fast").utf8)))
        #expect(record.isFast)
    }
}

@Suite("Transcript reader")
struct TranscriptReaderTests {
    @Test("reads complete lines and leaves a partial last line for later")
    func partial() throws {
        let temp = try TempDirectory()
        try temp.write(Data("one\ntwo\nthr".utf8), to: "t.jsonl")
        let url = temp.url.appending(path: "t.jsonl")
        let chunk = try TranscriptReader.read(url, from: 0, maxBytes: 1024)
        #expect(chunk.lines.map { String(bytes: $0, encoding: .utf8) } == ["one", "two"])
        #expect(chunk.newOffset == 8)
    }

    @Test("a line longer than the chunk is read whole; one past the cap is skipped")
    func longLines() throws {
        let temp = try TempDirectory()
        let long = String(repeating: "a", count: 3000)
        let huge = String(repeating: "b", count: 9000)
        try temp.write(Data("\(long)\n\(huge)\nend\n".utf8), to: "t.jsonl")
        let url = temp.url.appending(path: "t.jsonl")
        let first = try TranscriptReader.read(url, from: 0, maxBytes: 100, maxLineBytes: 5000)
        #expect(first.lines.first?.count == 3000)
        let second = try TranscriptReader.read(url, from: first.newOffset, maxBytes: 100, maxLineBytes: 5000)
        #expect(second.skippedLines == 1)
        #expect(second.newOffset == UInt64(3001 + 9001))
        let third = try TranscriptReader.read(url, from: second.newOffset, maxBytes: 100, maxLineBytes: 5000)
        #expect(third.lines.map { String(bytes: $0, encoding: .utf8) } == ["end"])
    }

    @Test("a rotated or truncated file restarts at zero but keeps dedup keys")
    func resume() {
        var cursor = TranscriptCursor(inode: 1, offset: 500)
        _ = cursor.remember("k")
        let rotated = TranscriptReader.resume(cursor, for: .init(inode: 2, size: 900, modifiedAt: .t0))
        #expect(rotated.offset == 0)
        #expect(rotated.recentMessageKeys == [TranscriptCursor.digest("k")])
        let truncated = TranscriptReader.resume(cursor, for: .init(inode: 1, size: 100, modifiedAt: .t0))
        #expect(truncated.offset == 0)
        let grown = TranscriptReader.resume(cursor, for: .init(inode: 1, size: 900, modifiedAt: .t0))
        #expect(grown.offset == 500)
    }

    @Test("dedup keys are bounded")
    func boundedKeys() {
        var cursor = TranscriptCursor(inode: 1)
        for index in 0..<(TranscriptCursor.maxKeys + 10) { _ = cursor.remember("k\(index)") }
        #expect(cursor.recentMessageKeys.count == TranscriptCursor.maxKeys)
        let evictedIsNew = cursor.remember("k0")
        let recentIsKnown = !cursor.remember("k20")
        #expect(evictedIsNew)
        #expect(recentIsKnown)
    }
}

@Suite("Transcript tailer")
struct TranscriptTailerTests {
    let sessionId = "11111111-1111-4111-8111-111111111111"
    let root = ClaudeRoot.make(path: URL(fileURLWithPath: "/unused"), isDefault: true)

    func makeRoot(_ temp: TempDirectory) -> ClaudeRoot {
        ClaudeRoot.make(path: temp.url, isDefault: true)
    }

    func write(_ lines: [String], to temp: TempDirectory, path: String) throws {
        try temp.write(Data((lines.joined(separator: "\n") + "\n").utf8), to: path)
    }

    func append(_ lines: [String], to temp: TempDirectory, path: String) throws {
        let handle = try FileHandle(forWritingTo: temp.url.appending(path: path))
        try handle.seekToEnd()
        try handle.write(contentsOf: Data((lines.joined(separator: "\n") + "\n").utf8))
        try handle.close()
    }

    @Test("counts each response once and reports live info for the session")
    func liveSession() async throws {
        let temp = try TempDirectory()
        let main = "projects/-Users-fixture-p/\(sessionId).jsonl"
        try write(
            [
                Line.prompt(),
                Line.assistant(id: "msg_1", tools: [("toolu_1", "Read")]),
                Line.assistant(id: "msg_1", tools: [("toolu_2", "Edit")]),  // same response, next block
                Line.toolResult("toolu_1"),
            ], to: temp, path: main)
        let tailer = TranscriptTailer(roots: [makeRoot(temp)], cursors: [:])
        await tailer.setLiveSessions([.init(rootId: ClaudeRoot.defaultId, sessionId: sessionId)])

        let batch = try #require(await tailer.tick(now: Date()))
        #expect(batch.deltas.count == 1)
        #expect(batch.deltas.first?.tokens.output == 100)
        let info = try #require(batch.sessions.first)
        #expect(info.gitBranch == "feature/x")
        #expect(info.model == "claude-opus-5-5")
        #expect(info.inFlightTool == "Edit")
        #expect(batch.caughtUp)

        try append([Line.toolResult("toolu_2"), Line.assistant(id: "msg_2", output: 7)], to: temp, path: main)
        let next = try #require(await tailer.tick(now: Date()))
        #expect(next.deltas.map(\.tokens.output) == [7])
        #expect(next.sessions.first?.inFlightTool == nil)
    }

    @Test("persisted cursors prevent double counting after a restart")
    func restart() async throws {
        let temp = try TempDirectory()
        let main = "projects/p/\(sessionId).jsonl"
        try write([Line.assistant(id: "a"), Line.assistant(id: "b")], to: temp, path: main)
        let first = TranscriptTailer(roots: [makeRoot(temp)], cursors: [:])
        let batch = try #require(await first.tick(now: Date()))
        #expect(batch.deltas.count == 2)

        try append([Line.assistant(id: "c")], to: temp, path: main)
        let second = TranscriptTailer(roots: [makeRoot(temp)], cursors: batch.cursors)
        let resumed = try #require(await second.tick(now: Date()))
        #expect(resumed.deltas.map(\.messageKey) == ["c|req_1"])
    }

    @Test("subagent transcripts count toward the parent session as sidechain usage")
    func subagents() async throws {
        let temp = try TempDirectory()
        try write(
            [Line.assistant(id: "sub_1", model: "claude-haiku-5-5", sidechain: true)], to: temp,
            path: "projects/p/\(sessionId)/subagents/agent-abc.jsonl")
        let tailer = TranscriptTailer(roots: [makeRoot(temp)], cursors: [:])
        let batch = try #require(await tailer.tick(now: Date()))
        let delta = try #require(batch.deltas.first)
        #expect(delta.sessionId == sessionId)
        #expect(delta.isSidechain)
        #expect(delta.model == "claude-haiku-5-5")
    }

    @Test("the first scan respects the read budget and reports backlog until caught up")
    func budget() async throws {
        let temp = try TempDirectory()
        let lines = (0..<40).map { Line.assistant(id: "m\($0)") }
        try write(lines, to: temp, path: "projects/p/\(sessionId).jsonl")
        var config = TranscriptTailer.Config()
        config.bytesPerSecond = 2000
        let tailer = TranscriptTailer(roots: [makeRoot(temp)], cursors: [:], config: config)

        var total = 0
        var ticks = 0
        var caughtUp = false
        while !caughtUp, ticks < 100 {
            if let batch = await tailer.tick(now: Date()) {
                total += batch.deltas.count
                caughtUp = batch.caughtUp
                if !caughtUp { #expect(batch.backlogBytes > 0) }
            }
            ticks += 1
        }
        #expect(total == 40)
        #expect(ticks > 5)
        #expect(caughtUp)
    }

    @Test("files outside the usage window are ignored")
    func window() async throws {
        let temp = try TempDirectory()
        let path = "projects/p/\(sessionId).jsonl"
        try write([Line.assistant(id: "old")], to: temp, path: path)
        try FileManager.default.setAttributes(
            [.modificationDate: Date().addingTimeInterval(-30 * 24 * 3600)],
            ofItemAtPath: temp.url.appending(path: path).path)
        let tailer = TranscriptTailer(roots: [makeRoot(temp)], cursors: [:])
        let batch = await tailer.tick(now: Date())
        #expect(batch?.deltas.isEmpty ?? true)
    }

    @Test("real-shaped fixture transcript yields the expected deduplicated totals")
    func fixture() async throws {
        let temp = try TempDirectory()
        let id = "00000000-0000-4000-8000-000000000006"
        try temp.write(try Fixture.data("transcripts/recent-1.jsonl"), to: "projects/p/\(id).jsonl")
        let tailer = TranscriptTailer(roots: [makeRoot(temp)], cursors: [:])
        await tailer.setLiveSessions([.init(rootId: ClaudeRoot.defaultId, sessionId: id)])
        let batch = try #require(await tailer.tick(now: Date()))
        let total = batch.deltas.reduce(TokenCounts.zero) { $0 + $1.tokens }
        #expect(batch.deltas.count == 4)
        #expect(
            total == TokenCounts(input: 8, output: 9735, cacheWrite5m: 17978, cacheWrite1h: 0, cacheRead: 1_402_077))
        #expect(batch.sessions.first?.inFlightTool == "Bash")
        #expect(batch.sessions.first?.gitBranch == "feature/fixture")
        // The newest response's request went out after the tool result at 20:53:01.769; its writes
        // carry no TTL breakdown, so they are 5-minute writes.
        let cache = try #require(batch.sessions.first?.promptCache)
        #expect(cache.refreshedAt == TranscriptRecord.parseDate("2026-11-16T20:53:01.769Z"))
        #expect(cache.ttl == PromptCache.fiveMinutes)
    }
}
