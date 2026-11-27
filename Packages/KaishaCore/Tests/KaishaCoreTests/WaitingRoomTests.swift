import Foundation
import Testing

@testable import KaishaCore

@Suite("Waiting room")
struct WaitingRoomTests {
    static let twelveHours = WaitingRoom.threshold(hours: 12)
    static let hour: TimeInterval = 3600
    static let pr = PRStatus(number: 7, url: nil, title: "t", ci: .passing, review: .approved, checkedAt: .t0)

    static func session(_ activity: Activity, quiet: TimeInterval?, id: String = "a") -> SessionState {
        var state = SessionState(
            id: id, rootId: ClaudeRoot.defaultId, name: id, cwd: "/tmp/\(id)", entrypoint: .cli, activity: activity,
            now: .t0)
        state.idleStartedAt = quiet.map { Date.t0.plus(-$0) }
        return state
    }

    struct Case: Sendable, CustomTestStringConvertible {
        let activity: Activity
        let quiet: TimeInterval?
        let threshold: TimeInterval?
        let waits: Bool
        var testDescription: String { "\(activity.code), quiet \(quiet.map { "\($0 / 3600) h" } ?? "—") → \(waits)" }
    }

    @Test(
        "who goes to the waiting room",
        arguments: [
            Case(activity: .idle, quiet: 12 * hour, threshold: twelveHours, waits: true),
            Case(activity: .idle, quiet: 12 * hour - 60, threshold: twelveHours, waits: false),
            Case(activity: .napping, quiet: 14 * hour, threshold: twelveHours, waits: true),
            Case(activity: .waitingOnPR(pr), quiet: 13 * hour, threshold: twelveHours, waits: true),
            Case(activity: .needsPermission(tool: "Bash"), quiet: 30 * hour, threshold: twelveHours, waits: false),
            Case(activity: .needsAnswer, quiet: 30 * hour, threshold: twelveHours, waits: false),
            Case(activity: .coding(target: nil), quiet: 30 * hour, threshold: twelveHours, waits: false),
            Case(activity: .error(nil), quiet: 30 * hour, threshold: twelveHours, waits: false),
            Case(activity: .rateLimited(resetsAt: nil), quiet: 30 * hour, threshold: twelveHours, waits: false),
            Case(activity: .leaving, quiet: 30 * hour, threshold: twelveHours, waits: false),
            Case(activity: .napping, quiet: nil, threshold: twelveHours, waits: false),
            Case(activity: .napping, quiet: 30 * hour, threshold: nil, waits: false),
            Case(activity: .idle, quiet: 3 * hour, threshold: WaitingRoom.threshold(hours: 2), waits: true),
        ])
    func rule(_ item: Case) {
        let state = Self.session(item.activity, quiet: item.quiet)
        #expect(WaitingRoom.isWaiting(state, now: .t0, after: item.threshold) == item.waits)
    }

    @Test("the settings value maps to a threshold: 0 is off, others are clamped to 1–72 h")
    func threshold() {
        #expect(WaitingRoom.threshold(hours: 0) == nil)
        #expect(WaitingRoom.threshold(hours: -3) == nil)
        #expect(WaitingRoom.threshold(hours: 1) == TimeInterval(3_600))
        #expect(WaitingRoom.threshold(hours: 12) == TimeInterval(43_200))
        #expect(WaitingRoom.threshold(hours: 500) == TimeInterval(259_200))
    }

    @Test("after 48 h in the waiting room a session is removed; 0 hours keeps it")
    func removal() {
        let wait = Self.twelveHours
        let remove = WaitingRoom.removeThreshold(hours: 48)
        let fresh = Self.session(.napping, quiet: 59 * Self.hour)
        let old = Self.session(.napping, quiet: 60 * Self.hour)
        #expect(WaitingRoom.isWaiting(fresh, now: .t0, after: wait))
        #expect(!WaitingRoom.isRemoved(fresh, now: .t0, after: wait, removeAfter: remove))
        #expect(WaitingRoom.isRemoved(old, now: .t0, after: wait, removeAfter: remove))
        #expect(!WaitingRoom.isRemoved(old, now: .t0, after: wait, removeAfter: nil))
        #expect(!WaitingRoom.isRemoved(old, now: .t0, after: nil, removeAfter: remove))
        let busy = Self.session(.coding(target: nil), quiet: 90 * Self.hour)
        #expect(!WaitingRoom.isRemoved(busy, now: .t0, after: wait, removeAfter: remove))
        #expect(WaitingRoom.removeThreshold(hours: 0) == nil)
        #expect(WaitingRoom.removeThreshold(hours: 500) == TimeInterval(168 * 3_600))
    }

    @Test("the snapshot lists the waiting room after everyone at work, and it isn't empty")
    func snapshotOrder() {
        var desk = Self.session(.coding(target: nil), quiet: nil, id: "desk")
        desk.deskIndex = 0
        let asking = Self.session(.needsAnswer, quiet: nil, id: "asking")
        let waiting = [
            Self.session(.napping, quiet: 26 * Self.hour, id: "w-old"),
            Self.session(.idle, quiet: 13 * Self.hour, id: "w-new"),
        ]
        let snapshot = OfficeSnapshot(
            seated: [desk], overflow: [asking], waitingRoom: WaitingRoom.ordered(waiting.reversed()), needsYouCount: 1,
            health: SourceHealth(), generatedAt: .t0)
        #expect(snapshot.atWork.map(\.id) == ["asking", "desk"])
        #expect(snapshot.waitingRoom.map(\.id) == ["w-old", "w-new"])  // longest-quiet first
        #expect(snapshot.allSessions.map(\.id) == ["asking", "desk", "w-old", "w-new"])
        let onlyWaiting = OfficeSnapshot(
            seated: [], overflow: [], waitingRoom: waiting, needsYouCount: 0, health: SourceHealth(), generatedAt: .t0)
        #expect(!onlyWaiting.isEmpty)
        #expect(onlyWaiting.atWork.isEmpty)
    }
}

@Suite("Waiting room: quiet clock")
struct QuietClockTests {
    let idA = "aaaaaaaa-0000-4000-8000-0000000000a1"

    func scan(_ entries: [RegistryEntry]) -> [RegistryScan] {
        [RegistryScan(rootId: ClaudeRoot.defaultId, rootExists: true, entries: entries)]
    }

    @Test("an idle session's quiet time starts at Claude Code's own status time, so it survives a relaunch")
    func usesRegistryStatusTime() {
        var reducer = StateReducer()
        let wentIdle = Date.t0.plus(-14 * 3600)
        reducer.applyRegistry(
            scan([registryEntry(sessionId: idA, status: "idle", statusUpdatedAt: wentIdle)]), now: .t0)
        let session = reducer.sessions[idA]
        #expect(session?.idleStartedAt == wentIdle)
        #expect(session.map { WaitingRoom.isWaiting($0, now: .t0, after: WaitingRoom.threshold(hours: 12)) } == true)
    }

    @Test("without a registry time, or with one in the future, the clock starts when Kaisha first sees it idle")
    func fallsBackToFirstSeen() {
        var reducer = StateReducer()
        reducer.applyRegistry(scan([registryEntry(sessionId: idA, status: "idle")]), now: .t0)
        #expect(reducer.sessions[idA]?.idleStartedAt == .t0)

        var future = StateReducer()
        future.applyRegistry(
            scan([registryEntry(sessionId: idA, status: "idle", statusUpdatedAt: .t0.plus(600))]), now: .t0)
        #expect(future.sessions[idA]?.idleStartedAt == .t0)
    }

    @Test("any activity clears the quiet clock, so the session goes back to work")
    func activityClears() {
        var reducer = StateReducer()
        let wentIdle = Date.t0.plus(-14 * 3600)
        reducer.applyRegistry(
            scan([registryEntry(sessionId: idA, status: "idle", statusUpdatedAt: wentIdle)]), now: .t0)
        reducer.applyRegistry(
            scan([registryEntry(sessionId: idA, status: "busy", statusUpdatedAt: .t0.plus(5))]), now: .t0.plus(5))
        let session = reducer.sessions[idA]
        #expect(session?.idleStartedAt == nil)
        #expect(session.map { WaitingRoom.isWaiting($0, now: .t0.plus(5), after: 12 * 3600) } == false)
    }
}
