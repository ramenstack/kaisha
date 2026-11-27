import Foundation
import Testing

@testable import KaishaCore

@Suite("Desk zones")
struct DeskZonesTests {
    /// A made-up layout: desks 6–11 are nearest the windows, nearest first; 0–5 are the back zone.
    static let windowOrder = [6, 7, 8, 9, 10, 11, 0, 1, 2, 3, 4, 5]
    static let windowZone = Set(windowOrder.prefix(6))

    static func session(_ activity: Activity, quiet: TimeInterval?) -> SessionState {
        var state = SessionState(
            id: "s", rootId: ClaudeRoot.defaultId, name: "s", cwd: "/tmp/s", entrypoint: .cli, activity: activity,
            now: .t0)
        state.idleStartedAt = quiet.map { Date.t0.plus(-$0) }
        return state
    }

    @Test(
        "which zone a session belongs in",
        arguments: [
            (Activity.coding(target: nil), nil as TimeInterval?, DeskZones.Zone.window),
            (.needsPermission(tool: nil), nil, .window),
            (.thinking, nil, .window),
            (.arriving, nil, .window),
            (.idle, 4 * 60, .window),
            (.idle, 5 * 60, .back),
            (.napping, 3600, .back),
            (
                .waitingOnPR(PRStatus(number: 1, url: nil, title: "t", ci: .pending, review: .none, checkedAt: .t0)),
                600, .back
            ),
            (.leaving, nil, .keep),
        ])
    func zone(activity: Activity, quiet: TimeInterval?, expected: DeskZones.Zone) {
        #expect(DeskZones.zone(for: Self.session(activity, quiet: quiet), now: .t0) == expected)
    }

    @Test("a fresh office: active sessions take the desks nearest the windows, quiet ones the farthest")
    func freshOffice() {
        var desks = DeskAllocator()
        let result = desks.assign(
            zoned: [("a", .window), ("q", .back), ("b", .window)], now: .t0, windowOrder: Self.windowOrder)
        #expect(result["a"] == 6)
        #expect(result["b"] == 7)
        #expect(result["q"] == 5)  // farthest from the windows
    }

    @Test("an active session moves to the windows, a quiet one moves away, the rest keep their desks")
    func movesBetweenZones() {
        var desks = DeskAllocator()
        _ = desks.assign(
            zoned: [("worker", .window), ("waker", .back), ("dozer", .window)], now: .t0,
            windowOrder: Self.windowOrder)
        #expect(desks.records["worker"]?.deskIndex == 6)
        #expect(desks.records["waker"]?.deskIndex == 5)
        #expect(desks.records["dozer"]?.deskIndex == 7)

        // "waker" starts working again; "dozer" has been quiet 5 minutes.
        let next = desks.assign(
            zoned: [("worker", .window), ("waker", .window), ("dozer", .back)], now: .t0.plus(300),
            windowOrder: Self.windowOrder)
        #expect(next["worker"] == 6)  // stays put
        // They swap: the quiet one takes the farthest desk, the other the free window desk.
        #expect(next["dozer"] == 5)
        #expect(next["waker"] == 7)
    }

    @Test("when its zone is full, a session stays at its desk")
    func fullZoneStaysPut() {
        var desks = DeskAllocator()
        let actives = (0..<6).map { ("w\($0)", DeskZones.Zone.window) }
        _ = desks.assign(zoned: actives + [("late", .back)], now: .t0, windowOrder: Self.windowOrder)
        let lateDesk = desks.records["late"]?.deskIndex
        #expect(lateDesk.map { !Self.windowZone.contains($0) } == true)
        // "late" becomes active, but all six window desks are taken.
        let next = desks.assign(zoned: actives + [("late", .window)], now: .t0.plus(60), windowOrder: Self.windowOrder)
        #expect(next["late"] == lateDesk)
    }

    @Test("a pinned desk wins over zones, and a leaving session keeps its desk")
    func pinsAndLeaving() {
        var desks = DeskAllocator()
        _ = desks.assign(zoned: [("bye", .window)], now: .t0, windowOrder: Self.windowOrder)
        let result = desks.assign(
            zoned: [("pinned", .back), ("bye", .keep)], now: .t0.plus(1), preferred: ["pinned": 6],
            windowOrder: Self.windowOrder)
        #expect(result["pinned"] == 6)
        // "bye" sat at 6; the pin took it, so it takes the nearest free desk instead of vanishing.
        #expect(result["bye"] == 7)
    }

    @Test("more sessions than desks: the extras have no desk")
    func overflow() {
        var desks = DeskAllocator()
        let many = (0..<13).map { ("s\($0)", DeskZones.Zone.window) }
        let result = desks.assign(zoned: many, now: .t0, windowOrder: Self.windowOrder)
        #expect(result.values.filter { $0 == nil }.count == 1)
        #expect(Set(result.values.compactMap { $0 }).count == 12)
    }

    @Test("a partial or invalid window order is completed with the missing desks")
    func completeOrder() {
        #expect(DeskAllocator.completeOrder([3, 3, -1, 99, 0], deskCount: 5) == [3, 0, 1, 2, 4])
    }
}
