import Darwin
import Foundation
import Testing

@testable import KaishaCore

enum HookFixtures {
    static func names() throws -> [String] {
        try FileManager.default.contentsOfDirectory(atPath: try Fixture.url("hooks").path)
            .filter { $0.hasSuffix(".json") }.sorted()
    }

    static func event(_ file: String, at date: Date = .t0) throws -> HookEvent {
        let payload = try #require(PayloadMinimizer.hook(try Fixture.data("hooks/\(file)")))
        let body = IngestEnvelope.body(kind: .hook, payload: payload, sentAt: date, bridgeVersion: "test")
        guard case .hook(let event) = try #require(IngestEvent.decode(body, receivedAt: date)) else {
            throw FixtureError.notHook
        }
        return event
    }

    enum FixtureError: Error { case notHook }
}

/// Socket paths must fit `sun_path` (104 bytes), so tests use a short temp dir.
final class ShortTempDirectory {
    let url: URL

    init() throws {
        let name = "k" + String(UUID().uuidString.prefix(8))
        url = URL(fileURLWithPath: NSTemporaryDirectory()).appending(path: name)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }
}

@Suite("IPC frames and envelopes")
struct FrameTests {
    @Test("frames round-trip and reject empty or oversized bodies")
    func frames() throws {
        let body = Data(#"{"v":1}"#.utf8)
        let frame = try #require(Frame.encode(body))
        #expect(frame.prefix(4) == Data([0, 0, 0, 7]))
        #expect(Frame.decode(frame) == body)
        #expect(Frame.encode(Data()) == nil)
        #expect(Frame.encode(Data(count: Frame.maxBodyBytes + 1)) == nil)
        #expect(Frame.bodyLength(header: Data([0x7F, 0xFF, 0xFF, 0xFF])) == nil)
        #expect(Frame.bodyLength(header: Data([0, 0, 0, 0])) == nil)
    }

    @Test("envelopes validate version, kind and payload")
    func envelopes() throws {
        let body = IngestEnvelope.body(
            kind: .hook, payload: Data(#"{"a":1}"#.utf8), sentAt: .t0, bridgeVersion: "0.1.0")
        let envelope = try #require(IngestEnvelope.decode(body))
        #expect(envelope.kind == .hook)
        #expect(envelope.bridgeVersion == "0.1.0")
        #expect(envelope.sentAt == .t0)
        for bad in [
            #"{"v":2,"kind":"hook","payload":{}}"#, #"{"v":1,"kind":"other","payload":{}}"#,
            #"{"v":1,"kind":"hook","payload":[]}"#, "garbage", #"{"kind":"hook","payload":{}}"#,
        ] {
            #expect(IngestEnvelope.decode(Data(bad.utf8)) == nil, "accepted \(bad)")
        }
    }
}

@Suite("Hook and status line payloads")
struct PayloadTests {
    @Test("every hook fixture decodes to its event")
    func allEvents() throws {
        let names = try HookFixtures.names()
        #expect(names.count >= 14)
        for name in names {
            let event = try HookFixtures.event(name)
            #expect(name.hasPrefix(event.name.rawValue), "\(name) decoded as \(event.name)")
            #expect(event.sessionId == "11111111-2222-4333-8444-555555555555")
        }
    }

    @Test("minimized payloads drop prompts, contents, messages, responses and free-text errors")
    func minimization() throws {
        for name in try HookFixtures.names() {
            let minimized = try #require(PayloadMinimizer.hook(try Fixture.data("hooks/\(name)")))
            let text = String(bytes: minimized, encoding: .utf8) ?? ""
            #expect(!text.contains("SECRET"), "\(name) leaked: \(text)")
        }
    }

    @Test("tool hints keep only what a display target needs")
    func hints() throws {
        let bash = try HookFixtures.event("PreToolUse.json")
        #expect(bash.toolName == "Bash")
        #expect(bash.tool.command == "npm test --token=sk-live-123")
        let edit = try HookFixtures.event("PostToolUse.json")
        #expect(edit.tool.filePath == "/Users/fixture/Projects/p/src/secret_config.ts")
        let fetch = try HookFixtures.event("PreToolUse-WebFetch.json")
        #expect(fetch.tool.url?.hasPrefix("https://docs.example.com/") == true)
        let agent = try HookFixtures.event("PreToolUse-Agent.json")
        #expect(agent.tool.subagentType == "Explore")
    }

    @Test("StopFailure keeps its error code; tool failures drop their output")
    func errorCodes() throws {
        #expect(try HookFixtures.event("StopFailure.json").errorCode == "rate_limit")
        #expect(try HookFixtures.event("PostToolUseFailure.json").errorCode == nil)
    }

    @Test("critical events: permission, notification, stop")
    func critical() throws {
        #expect(try HookFixtures.event("PermissionRequest.json").isCritical)
        #expect(try HookFixtures.event("Notification.json").isCritical)
        #expect(try HookFixtures.event("Stop.json").isCritical)
        #expect(try !HookFixtures.event("PostToolUse.json").isCritical)
    }

    @Test("invalid session ids and unknown events are rejected")
    func rejects() {
        for payload in [
            #"{"session_id":"../../x","hook_event_name":"Stop"}"#, #"{"session_id":"short","hook_event_name":"Stop"}"#,
            #"{"session_id":"11111111-2222-4333-8444-555555555555","hook_event_name":"Evil"}"#,
            #"{"session_id":"11111111-2222-4333-8444-555555555555"}"#,
        ] {
            let body = IngestEnvelope.body(kind: .hook, payload: Data(payload.utf8), sentAt: .t0, bridgeVersion: "t")
            #expect(IngestEvent.decode(body, receivedAt: .t0) == nil, "accepted \(payload)")
        }
    }

    @Test("status line: limits (epoch seconds), cost, context, model and PR")
    func statusLine() throws {
        let payload = try #require(PayloadMinimizer.statusLine(try Fixture.data("statusline/full.json")))
        #expect(!(String(bytes: payload, encoding: .utf8) ?? "").contains("SECRET"))
        let body = IngestEnvelope.body(kind: .statusline, payload: payload, sentAt: .t0, bridgeVersion: "t")
        guard case .statusLine(let snapshot) = try #require(IngestEvent.decode(body, receivedAt: .t0)) else {
            Issue.record("not a status line")
            return
        }
        #expect(snapshot.fiveHour == .init(usedPercentage: 63, resetsAt: Date(timeIntervalSince1970: 1_794_870_000)))
        #expect(snapshot.sevenDay?.usedPercentage == 21.5)
        #expect(snapshot.costUSD == Decimal(string: "1.2345"))
        #expect(snapshot.contextUsedPercentage == 42.5)
        #expect(snapshot.modelDisplayName == "Opus 5.5")
        #expect(snapshot.pr?.number == 42)
        #expect(snapshot.pr?.review == .changesRequested)
    }

    @Test("a minimal status line (no limits, null context) still decodes")
    func minimalStatusLine() throws {
        let payload = try #require(PayloadMinimizer.statusLine(try Fixture.data("statusline/minimal.json")))
        let body = IngestEnvelope.body(kind: .statusline, payload: payload, sentAt: .t0, bridgeVersion: "t")
        guard case .statusLine(let snapshot) = try #require(IngestEvent.decode(body, receivedAt: .t0)) else { return }
        #expect(snapshot.fiveHour == nil)
        #expect(snapshot.contextUsedPercentage == nil)
        #expect(snapshot.pr == nil)
    }

    @Test("oversized hook payloads are reduced to fit one frame")
    func largeWrite() throws {
        let content = String(repeating: "x", count: 3 << 20)
        let raw = Line.json([
            "session_id": "11111111-2222-4333-8444-555555555555", "hook_event_name": "PermissionRequest",
            "tool_name": "Write", "tool_input": ["file_path": "/p/big.txt", "content": content],
        ])
        let payload = try #require(PayloadMinimizer.hook(Data(raw.utf8)))
        #expect(payload.count < 1024)
    }
}

@Suite("Ingest queue")
struct IngestQueueTests {
    @Test("drops the oldest non-critical items first and never drops critical ones")
    func priorities() {
        let queue = IngestQueue<Int>(capacity: 3)
        queue.push(1, critical: false)
        queue.push(2, critical: true)
        queue.push(3, critical: false)
        queue.push(4, critical: false)  // drops 1
        #expect(queue.drain() == [2, 3, 4])
        for index in 0..<3 { queue.push(100 + index, critical: true) }
        queue.push(200, critical: false)  // all critical: the newcomer is dropped
        queue.push(300, critical: true)  // critical always kept
        #expect(queue.drain() == [100, 101, 102, 300])
        #expect(queue.droppedCount == 2)
    }
}

@Suite("Unix socket ingest", .serialized)
struct SocketTests {
    func frame(_ fixture: String) throws -> Data {
        let payload = try #require(PayloadMinimizer.hook(try Fixture.data("hooks/\(fixture)")))
        return try #require(
            Frame.encode(IngestEnvelope.body(kind: .hook, payload: payload, sentAt: Date(), bridgeVersion: "t")))
    }

    func waitFor(_ condition: () -> Bool) async {
        for _ in 0..<200 where !condition() { try? await Task.sleep(for: .milliseconds(10)) }
    }

    @Test("a frame sent by the client arrives as a validated event; the socket is private")
    func roundTrip() async throws {
        let temp = try ShortTempDirectory()
        let server = IngestServer(kaishaHome: temp.url)
        #expect(server.start())
        defer { server.stop() }

        var info = stat()
        #expect(lstat(server.socketURL.deletingLastPathComponent().path, &info) == 0)
        #expect(info.st_mode & 0o777 == 0o700)
        #expect(lstat(server.socketURL.path, &info) == 0)
        #expect(info.st_mode & 0o077 == 0)

        let stream = server.events()
        #expect(UnixSocketClient.send(try frame("PermissionRequest.json"), to: server.socketURL.path))
        var iterator = stream.makeAsyncIterator()
        let batch = try #require(await iterator.next())
        guard case .hook(let event) = try #require(batch.first) else { return }
        #expect(event.name == .permissionRequest)
        #expect(event.toolName == "Write")
    }

    @Test("connections from another user are rejected")
    func wrongUser() async throws {
        let temp = try ShortTempDirectory()
        let server = IngestServer(kaishaHome: temp.url, peerAllowed: { _ in false })
        #expect(server.start())
        defer { server.stop() }
        _ = UnixSocketClient.send(try frame("Stop.json"), to: server.socketURL.path)
        await waitFor { server.stats.socket.rejectedPeers > 0 }
        #expect(server.stats.socket.rejectedPeers == 1)
        #expect(server.stats.accepted == 0)
    }

    @Test("oversized and malformed frames are counted and dropped")
    func badFrames() async throws {
        let temp = try ShortTempDirectory()
        let server = IngestServer(kaishaHome: temp.url)
        #expect(server.start())
        defer { server.stop() }
        _ = UnixSocketClient.send(Data([0x00, 0x10, 0x00, 0x01]) + Data(count: 16), to: server.socketURL.path)
        _ = UnixSocketClient.send(try #require(Frame.encode(Data("not json".utf8))), to: server.socketURL.path)
        await waitFor { server.stats.socket.oversized > 0 && server.stats.invalid > 0 }
        #expect(server.stats.socket.oversized == 1)
        #expect(server.stats.invalid == 1)
        #expect(server.stats.accepted == 0)
    }

    @Test("a flood is bounded and keeps critical events")
    func flood() async throws {
        let temp = try ShortTempDirectory()
        let server = IngestServer(kaishaHome: temp.url, capacity: 50)
        #expect(server.start())
        defer { server.stop() }
        let noise = try frame("PostToolUse.json")
        let critical = try frame("PermissionRequest.json")
        var sent = 0
        for index in 0..<400
        where UnixSocketClient.send(index == 200 ? critical : noise, to: server.socketURL.path, deadline: .seconds(2)) {
            sent += 1
        }
        #expect(sent == 400)
        for _ in 0..<1000 where server.stats.accepted + server.stats.socket.incomplete < 400 {
            try? await Task.sleep(for: .milliseconds(10))
        }
        #expect(server.stats.accepted == 400)

        var events: [IngestEvent] = []
        var iterator = server.events().makeAsyncIterator()
        if let batch = await iterator.next() { events = batch }
        #expect(events.count <= 51)
        #expect(events.contains { if case .hook(let event) = $0 { event.name == .permissionRequest } else { false } })
    }

    @Test("sending with no server is a silent no-op")
    func noServer() throws {
        let temp = try ShortTempDirectory()
        #expect(!UnixSocketClient.send(try frame("Stop.json"), to: temp.url.appending(path: "run/ingest.sock").path))
    }

    @Test("refuses to replace something that isn't a socket")
    func refusesNonSocket() throws {
        let temp = try ShortTempDirectory()
        try FileManager.default.createDirectory(at: temp.url.appending(path: "run"), withIntermediateDirectories: true)
        try Data("x".utf8).write(to: temp.url.appending(path: "run/ingest.sock"))
        let server = IngestServer(kaishaHome: temp.url)
        #expect(!server.start())
        #expect(server.stats.lastError != nil)
    }

    @Test("the client retries while the listen backlog is full, then gets through")
    func fullBacklog() async throws {
        let temp = try ShortTempDirectory()
        let path = temp.url.appending(path: "s.sock").path
        let listener = socket(AF_UNIX, SOCK_STREAM, 0)
        defer { close(listener) }
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: Array(path.utf8))
            buffer[path.utf8.count] = 0
        }
        address.sun_len = UInt8(MemoryLayout<sockaddr_un>.size)
        let bound = withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                bind(listener, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
            }
        }
        #expect(bound == 0)
        #expect(listen(listener, 1) == 0)

        // Fill the backlog with connections nobody accepts yet.
        var fillers: [Int32] = []
        for _ in 0..<8 {
            let fd = socket(AF_UNIX, SOCK_STREAM, 0)
            _ = fcntl(fd, F_SETFL, O_NONBLOCK)
            let result = withUnsafePointer(to: &address) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    connect(fd, $0, socklen_t(MemoryLayout<sockaddr_un>.size))
                }
            }
            fillers.append(fd)
            if result != 0 { break }  // backlog full
        }
        defer { fillers.forEach { close($0) } }

        // Start draining after 100 ms.
        let drain = Task.detached {
            try? await Task.sleep(for: .milliseconds(100))
            for _ in 0..<20 {
                let client = accept(listener, nil, nil)
                guard client >= 0 else { continue }
                var buffer = [UInt8](repeating: 0, count: 64)
                _ = read(client, &buffer, buffer.count)
                close(client)
            }
        }
        let frame = try #require(Frame.encode(Data("{}".utf8)))
        #expect(UnixSocketClient.send(frame, to: path, deadline: .seconds(1)))
        drain.cancel()
    }
}
