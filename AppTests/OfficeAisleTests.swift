import KaishaCore
import SpriteKit
import XCTest

@testable import Kaisha

/// The aisles walks follow (`OfficeLayout.aisleLinks`).
@MainActor
final class OfficeAisleTests: XCTestCase {
    /// Every aisle link and every spot's way onto the aisles keeps a shadow's width from anyone at
    /// another spot and from furniture, and every spot can reach every other.
    func testAislesKeepClearOfSpotsAndFurniture() {
        let spots =
            OfficeLayout.slots.map(\.spot)
            + [.bucho, .copier, .filing, .shredder, .timeClock, .elevator].flatMap {
                OfficeLayout.standSpots($0).map(\.spot)
            }
        let links = OfficeLayout.aisleLinks + spots.map { ($0.point, $0.aisle) }
        var problems: [String] = []
        for (from, to) in links {
            for spot in spots where spot.point != from && spot.point != to {
                let gap = Self.distance(from: spot.point, toSegment: from, to)
                if gap < Aisles.spotClearance {
                    problems.append("\(from)–\(to) passes \(gap) from the spot \(spot.point)")
                }
            }
            for (name, box) in OfficeLayout.furniture {
                let gap =
                    (0...100).map { step -> CGFloat in
                        let t = CGFloat(step) / 100
                        let point = CGPoint(x: from.x + (to.x - from.x) * t, y: from.y + (to.y - from.y) * t)
                        return OfficeLayoutOverlapTests.distance(from: point, to: box)
                    }.min() ?? 0
                if gap < Aisles.furnitureClearance { problems.append("\(from)–\(to) passes \(gap) from \(name)") }
            }
        }
        for spot in spots {
            XCTAssert(Aisles.nodes.contains(spot.aisle), "\(spot.point) joins the aisles off the network")
            for other in spots where other.point != spot.point {
                let route = Aisles.route(from: spot, to: other)
                XCTAssert(route.count > 2, "no route from \(spot.point) to \(other.point)")
            }
        }
        XCTAssert(problems.isEmpty, problems.joined(separator: "\n"))
    }

    static func distance(from point: CGPoint, toSegment from: CGPoint, _ to: CGPoint) -> CGFloat {
        let dx = to.x - from.x
        let dy = to.y - from.y
        let length = dx * dx + dy * dy
        let t = length == 0 ? 0 : max(0, min(1, ((point.x - from.x) * dx + (point.y - from.y) * dy) / length))
        return hypot(from.x + t * dx - point.x, from.y + t * dy - point.y)
    }

}
