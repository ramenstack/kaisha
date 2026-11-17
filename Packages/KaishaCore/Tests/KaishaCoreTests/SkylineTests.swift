import Foundation
import Testing

@testable import KaishaCore

@Suite("Skyline")
struct SkylineTests {
    static func calendar(_ zone: String = "Asia/Tokyo") -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: zone) ?? .gmt
        return calendar
    }

    static func date(_ text: String, _ zone: String = "Asia/Tokyo") -> Date {
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = TimeZone(identifier: zone)
        formatter.formatOptions = [.withFullDate, .withTime, .withColonSeparatorInTime, .withDashSeparatorInDate]
        return formatter.date(from: text) ?? .distantPast
    }

    @Test(
        "the local clock picks the sky",
        arguments: [
            ("2026-11-17T00:30:00", SkyPhase.night), ("2026-11-17T04:59:59", .night), ("2026-11-17T05:00:00", .dusk),
            ("2026-11-17T06:59:00", .dusk), ("2026-11-17T07:00:00", .day), ("2026-11-17T12:00:00", .day),
            ("2026-11-17T16:59:59", .day), ("2026-11-17T17:00:00", .dusk), ("2026-11-17T18:30:00", .dusk),
            ("2026-11-17T19:00:00", .night), ("2026-11-17T23:59:59", .night),
        ])
    func phase(time: String, expected: SkyPhase) {
        #expect(Skyline.phase(at: Self.date(time), calendar: Self.calendar()) == expected)
    }

    @Test(
        "the next change is the next boundary on the wall clock",
        arguments: [
            ("2026-11-17T16:59:00", "2026-11-17T17:00:00"), ("2026-11-17T17:00:00", "2026-11-17T19:00:00"),
            ("2026-11-17T23:00:00", "2026-11-18T05:00:00"), ("2026-11-17T06:10:00", "2026-11-17T07:00:00"),
        ])
    func nextChange(from: String, expected: String) {
        #expect(Skyline.nextChange(after: Self.date(from), calendar: Self.calendar()) == Self.date(expected))
    }

    @Test("DST: the change still lands on 05:00 local")
    func daylightSaving() {
        let zone = "America/New_York"  // clocks spring forward at 02:00 on 2026-03-08
        let next = Skyline.nextChange(after: Self.date("2026-03-08T01:00:00", zone), calendar: Self.calendar(zone))
        #expect(next == Self.date("2026-03-08T05:00:00", zone))
        #expect(next.timeIntervalSince(Self.date("2026-03-08T01:00:00", zone)) == 3 * 3_600)
    }

    @Test("the city is deterministic and spans the whole width")
    func city() {
        let city = Skyline(width: 150, height: 60)
        #expect(city == Skyline(width: 150, height: 60))
        #expect(city != Skyline(width: 150, height: 60, seed: 7))
        for near in [false, true] {
            let row = city.buildings.filter { $0.near == near }.sorted { $0.x < $1.x }
            #expect(row.first.map { $0.x <= 0 } == true)
            #expect(row.last.map { $0.x + $0.width >= 150 } == true)
            #expect(row.allSatisfy { $0.height > 0 && $0.height <= 60 })
        }
        let far = city.buildings.filter { !$0.near }.map(\.height).max() ?? 0
        let near = city.buildings.filter(\.near).map(\.height).max() ?? 0
        #expect(far > near)
    }

    @Test("windows light up at dusk and more at night; none by day")
    func litWindows() {
        let city = Skyline(width: 300, height: 60)
        func lit(_ phase: SkyPhase) -> Int {
            city.buildings.map { city.litWindows(of: $0, phase: phase).count }.reduce(0, +)
        }
        let all = city.buildings.map { city.windows(of: $0).count }.reduce(0, +)
        #expect(lit(.day) == 0)
        #expect(lit(.dusk) > 0)
        #expect(lit(.night) > lit(.dusk))
        #expect(Double(lit(.night)) / Double(all) > 0.4 && Double(lit(.night)) / Double(all) < 0.7)
        for building in city.buildings {
            let dusk = Set(city.litWindows(of: building, phase: .dusk))
            #expect(dusk.isSubset(of: Set(city.litWindows(of: building, phase: .night))))
            #expect(city.windows(of: building).allSatisfy { $0.x < building.width && $0.y < building.height })
        }
    }
}
