import Foundation
import Testing

@testable import KaishaCore

/// End to end inside Core: registry file → pipeline → real ingest socket → snapshot.
@Suite("Pipeline integration", .serialized)
struct PipelineIntegrationTests {
    let sessionId = "11111111-2222-4333-8444-555555555555"

    @Test("a permission request through the socket shows as needs-you within 1 s")
    func permissionWithinOneSecond() async throws {
        let temp = try ShortTempDirectory()
        let claude = temp.url.appending(path: "c")
        try FileManager.default.createDirectory(
            at: claude.appending(path: "sessions"), withIntermediateDirectories: true)
        try registryJSON(pid: 4242, sessionId: sessionId, status: "busy", name: "Alpha")
            .write(to: claude.appending(path: "sessions/4242.json"))
        let paths = Paths(
            kaishaHome: temp.url.appending(path: "k"), appSupport: temp.url.appending(path: "a"),
            claudeRoots: [ClaudeRoot.make(path: claude, isDefault: true)], homeDirectory: temp.url)
        let pipeline = SessionPipeline(
            paths: paths, environment: ["PATH": "/nonexistent"], liveness: FakeLiveness(alive: [4242]), prConfig: nil)
        let stream = await pipeline.snapshots()
        var iterator = stream.makeAsyncIterator()

        var seated = false
        while !seated, let snapshot = await iterator.next() {
            seated = snapshot.seated.contains { $0.id == sessionId && $0.activity == .thinking }
            #expect(snapshot.health.ingestListening)
        }

        let payload = try #require(PayloadMinimizer.hook(try Fixture.data("hooks/PermissionRequest.json")))
        let frame = try #require(
            Frame.encode(IngestEnvelope.body(kind: .hook, payload: payload, sentAt: Date(), bridgeVersion: "t")))
        let sentAt = ContinuousClock.now
        #expect(UnixSocketClient.send(frame, to: paths.kaishaHome.appending(path: "run/ingest.sock").path))

        var noticed: Duration?
        while noticed == nil, let snapshot = await iterator.next() {
            if snapshot.needsYouCount == 1,
                snapshot.seated.first(where: { $0.id == sessionId })?.activity == .needsPermission(tool: "Write")
            {
                noticed = sentAt.duration(to: .now)
            }
        }
        let elapsed = try #require(noticed)
        #expect(elapsed < .seconds(1), "took \(elapsed)")

        // A status line snapshot brings plan limits and the session's cost.
        let status = try #require(PayloadMinimizer.statusLine(try Fixture.data("statusline/full.json")))
        let statusFrame = try #require(
            Frame.encode(IngestEnvelope.body(kind: .statusline, payload: status, sentAt: Date(), bridgeVersion: "t")))
        #expect(UnixSocketClient.send(statusFrame, to: paths.kaishaHome.appending(path: "run/ingest.sock").path))
        var limits: PlanLimits?
        while limits == nil, let snapshot = await iterator.next() { limits = snapshot.limits }
        #expect(limits?.fiveHour?.usedPercentage == 63)
        await pipeline.stop()
    }

    @Test("a session quiet for 14 h starts in the waiting room; turning it off brings it back to a desk")
    func waitingRoom() async throws {
        let quiet = "22222222-3333-4444-8555-666666666666"
        let temp = try ShortTempDirectory()
        let claude = temp.url.appending(path: "c")
        try FileManager.default.createDirectory(
            at: claude.appending(path: "sessions"), withIntermediateDirectories: true)
        try registryJSON(pid: 4343, sessionId: sessionId, status: "busy", name: "Working")
            .write(to: claude.appending(path: "sessions/4343.json"))
        let wentIdle = Date().addingTimeInterval(-14 * 3600)
        try registryJSON(pid: 4444, sessionId: quiet, status: "idle", name: "Quiet", statusUpdatedAt: wentIdle)
            .write(to: claude.appending(path: "sessions/4444.json"))
        let paths = Paths(
            kaishaHome: temp.url.appending(path: "k"), appSupport: temp.url.appending(path: "a"),
            claudeRoots: [ClaudeRoot.make(path: claude, isDefault: true)], homeDirectory: temp.url)
        let pipeline = SessionPipeline(
            paths: paths, environment: ["PATH": "/nonexistent"], liveness: FakeLiveness(alive: [4343, 4444]),
            prConfig: nil)
        let stream = await pipeline.snapshots()
        var iterator = stream.makeAsyncIterator()

        var first: OfficeSnapshot?
        while first == nil, let snapshot = await iterator.next() {
            if snapshot.allSessions.count == 2 { first = snapshot }
        }
        let snapshot = try #require(first)
        #expect(snapshot.waitingRoom.map(\.id) == [quiet])
        #expect(snapshot.seated.map(\.id) == [sessionId])
        #expect(snapshot.waitingRoom.first?.deskIndex == nil)

        await pipeline.setWaitingRoom(hours: 0)
        var back = false
        while !back, let next = await iterator.next() {
            back = next.waitingRoom.isEmpty && next.seated.contains { $0.id == quiet && $0.deskIndex != nil }
        }
        #expect(back)

        await pipeline.setWaitingRoom(hours: 24)  // 14 h quiet is under 24 h: stays at its desk
        await pipeline.setWaitingRoom(hours: 12)
        var waitingAgain = false
        while !waitingAgain, let next = await iterator.next() { waitingAgain = next.waitingRoom.map(\.id) == [quiet] }
        #expect(waitingAgain)
        await pipeline.stop()
    }
}
