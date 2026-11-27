import Foundation
import Testing

@testable import KaishaCore

@Suite("Office simulator")
struct SimulatorTests {
    static func timeline(_ name: String) throws -> SimulatorTimeline {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appending(path: "Simulator/\(name).json")
        return try SimulatorTimeline.parse(try Data(contentsOf: url))
    }

    @Test("both shipped timelines parse", arguments: ["all-states", "busy-morning"])
    func parses(name: String) throws {
        let timeline = try Self.timeline(name)
        #expect(!timeline.steps.isEmpty)
        #expect(!timeline.sessions.isEmpty)
    }

    @Test("all-states shows every activity kind at some point, twelve at a time")
    func allStates() throws {
        let timeline = try Self.timeline("all-states")
        var seen = Set<String>()
        for second in stride(from: 0.0, to: timeline.duration, by: 1) {
            let snapshot = timeline.snapshot(at: second, now: .t0)
            #expect(snapshot.seated.count <= 12)
            seen.formUnion(snapshot.seated.map(\.activity.code))
        }
        let expected: Set = [
            "arriving", "thinking", "coding", "running", "reading", "delegating", "needsPermission", "needsAnswer",
            "waitingOnPR", "idle", "napping", "done", "error", "compacting", "rateLimited",
        ]
        #expect(expected.isSubset(of: seen), "missing \(expected.subtracting(seen))")
    }

    @Test("playback: arrival order, time in state, needs-you count, leaving and looping")
    func playback() throws {
        let timeline = try Self.timeline("busy-morning")
        #expect(timeline.snapshot(at: 0, now: .t0).seated.map(\.name) == ["Shop checkout"])
        let atTwelve = timeline.snapshot(at: 13, now: .t0)
        let shop = try #require(atTwelve.seated.first { $0.name == "Shop checkout" })
        #expect(shop.activity == .needsPermission(tool: "Bash"))
        #expect(shop.activitySince == .t0.plus(-1))
        #expect(atTwelve.needsYouCount == 1)
        #expect(!timeline.snapshot(at: 56, now: .t0).seated.contains { $0.name == "Docs research" })
        #expect(timeline.snapshot(at: 60, now: .t0).seated.map(\.name) == ["Shop checkout"])  // looped
        #expect(timeline.snapshot(at: 13, now: .t0).limits?.fiveHour?.usedPercentage == 58)
        // Two sessions quiet for 26 h and 14 h start in the waiting room, longest-quiet first.
        let start = timeline.snapshot(at: 0, now: .t0)
        #expect(start.waitingRoom.map(\.name) == ["Release notes", "Old spike"])
        #expect(!start.seated.contains { $0.name == "Old spike" })
    }

    @Test("invalid timelines are rejected with a reason")
    func invalid() {
        #expect(throws: SimulatorTimeline.ParseError.self) { try SimulatorTimeline.parse(Data("[]".utf8)) }
        let badStep = #"{"sessions":[{"key":"a","name":"A"}],"steps":[{"at":0,"session":"zz","activity":"idle"}]}"#
        #expect(throws: SimulatorTimeline.ParseError.self) { try SimulatorTimeline.parse(Data(badStep.utf8)) }
        let badActivity = #"{"sessions":[{"key":"a","name":"A"}],"steps":[{"at":0,"session":"a","activity":"dance"}]}"#
        #expect(throws: SimulatorTimeline.ParseError.self) { try SimulatorTimeline.parse(Data(badActivity.utf8)) }
    }
}
