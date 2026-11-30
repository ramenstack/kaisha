import KaishaCore
import SpriteKit
import XCTest

@testable import Kaisha

/// Every place a character can be, in every state it can show there, against every other place:
/// worst-case plates (14 characters, FR-18) and every bubble, measured from real nodes. Catches a
/// collision even if no timeline happens to put the two sessions there at once.
@MainActor
final class OfficeLayoutOverlapTests: XCTestCase {
    /// The longest plate FR-18 allows (Menlo is monospaced, so any 14 characters are as wide).
    static let worstName = String(repeating: "W", count: 13) + "…"

    /// One place a character can stand or sit, and the states it can show there.
    struct Spot {
        let name: String
        let grid: CGPoint
        let facing: ScreenFacing
        let overlay: OverlayPlacement
        /// (activity, waiting at the desk because its place is full)
        let states: [(Activity, atDesk: Bool)]
    }

    /// What one character draws at a spot in one state, in scene coordinates.
    struct Sprite {
        let label: String
        let body: CGRect
        let overlays: [(part: String, rect: CGRect)]
        var all: [(part: String, rect: CGRect)] { [("body", body)] + overlays }
    }

    // MARK: Office

    func testEverySpotIsClearOfEveryOtherInEveryState() {
        // Not the elevator doorway: no plate or bubble shows there (arrivals wait inside and walk
        // out with them hidden; leavers fade out). `OfficeWalkTests` checks bodies passing it.
        let sprites = Self.officeSpots.filter { !$0.name.hasPrefix("elevator") }.flatMap(Self.sprites(at:))
        let texts = Self.officeTexts()
        var problems = Set<String>()
        for (index, mine) in sprites.enumerated() {
            Self.checkAlone(mine, texts: texts, into: &problems)
            for theirs in sprites[(index + 1)...] where Self.spotName(mine) != Self.spotName(theirs) {
                Self.check(mine, theirs, into: &problems)
            }
        }
        XCTAssert(
            problems.isEmpty, "\(problems.count) overlaps:\n" + problems.sorted().prefix(80).joined(separator: "\n"))
    }

    func testNoOneStandsInsideFurnitureOrAnotherCharacter() {
        var problems: [String] = []
        let spots = Self.officeSpots
        for (index, spot) in spots.enumerated() {
            for other in spots[(index + 1)...] {
                let distance = hypot(spot.grid.x - other.grid.x, spot.grid.y - other.grid.y)
                if distance < 0.5 { problems.append("\(spot.name) and \(other.name) are \(distance) tiles apart") }
            }
            for (name, footprint) in OfficeLayout.furniture {
                let gap = Self.distance(from: spot.grid, to: footprint)
                if gap < 0.2 { problems.append("\(spot.name) stands inside the \(name) (\(gap) tiles)") }
            }
        }
        XCTAssert(problems.isEmpty, problems.joined(separator: "\n"))
    }

    func testFullPlacesSendTheRestBackToTheirDesks() {
        XCTAssertNotNil(OfficeLayout.standSpot(.copier, index: 0))
        XCTAssertNil(OfficeLayout.standSpot(.copier, index: 1))
        XCTAssertNotNil(OfficeLayout.standSpot(.bucho, index: 0))
        XCTAssertNil(OfficeLayout.standSpot(.bucho, index: 1))
        XCTAssertEqual(OfficeLayout.standSpot(.elevator, index: 5)?.point, OfficeLayout.elevator)
        XCTAssertNil(OfficeLayout.standSpot(.desk, index: 0))
    }

    /// Active sessions sit at the windows (FR-33): the window zone is the window island, desks 0–5
    /// (`scripts/desk-zones-check.sh` relies on it).
    func testWindowZoneIsTheWindowIsland() {
        let windowIsland = Set(OfficeLayout.slots.indices.filter { OfficeLayout.slots[$0].seat.y < 2 })
        XCTAssertEqual(windowIsland, Set(0..<6))
        XCTAssertEqual(Set(OfficeLayout.desksByWindowDistance.prefix(6)), windowIsland)
    }

    // MARK: Waiting room

    func testWaitingRoomSeatsAreClear() {
        let sprites = WaitingRoomLayout.seats.enumerated().flatMap { index, seat in
            Self.sprites(
                at: Spot(
                    name: "bench seat \(index)", grid: seat.point, facing: seat.facing, overlay: seat.overlay,
                    states: [(.napping, false)]))
        }
        let texts = Self.waitingRoomTexts()
        var problems = Set<String>()
        for (index, mine) in sprites.enumerated() {
            Self.checkAlone(mine, texts: texts, into: &problems)
            for theirs in sprites[(index + 1)...] { Self.check(mine, theirs, into: &problems) }
        }
        let props = [
            WaitingRoomLayout.vendingMachine, WaitingRoomLayout.waterCooler, WaitingRoomLayout.magazineRack,
            WaitingRoomLayout.reception, WaitingRoomLayout.plant,
        ]
        for seat in WaitingRoomLayout.seats {
            for prop in props where Self.distance(from: seat.point, to: prop) < 0.2 {
                problems.insert("a bench seat at \(seat.point) is inside a prop")
            }
        }
        XCTAssert(problems.isEmpty, problems.sorted().joined(separator: "\n"))
    }

    // MARK: Spots

    /// Activities that keep a session at its desk, plus the ones whose place can be full.
    static let deskStates: [(Activity, atDesk: Bool)] = {
        let pr = { (ci: PRStatus.CI) in
            Activity.waitingOnPR(
                PRStatus(number: 1, url: nil, title: "", ci: ci, review: .none, checkedAt: .distantPast))
        }
        let seated: [Activity] = [
            .arriving, .thinking, .coding(target: nil), .delegating(count: 2), .delegating(count: 12), .needsAnswer,
            pr(.pending), pr(.passing), pr(.failing), pr(.none), .idle, .napping, .done, .error(nil), .unknown,
        ]
        let full: [Activity] = [
            .running(target: nil), .reading(target: nil), .compacting, .needsPermission(tool: nil),
            .rateLimited(resetsAt: nil),
        ]
        return seated.map { ($0, false) } + full.map { ($0, true) }
    }()

    static var officeSpots: [Spot] {
        var spots = OfficeLayout.slots.enumerated().map { index, slot in
            Spot(name: "desk \(index)", grid: slot.seat, facing: slot.facing, overlay: slot.overlay, states: deskStates)
        }
        let places: [(AnimationClip.Place, Activity)] = [
            (.bucho, .needsPermission(tool: nil)), (.copier, .running(target: nil)), (.filing, .reading(target: nil)),
            (.shredder, .compacting), (.timeClock, .rateLimited(resetsAt: nil)), (.elevator, .leaving),
        ]
        for (place, activity) in places {
            for (index, spot) in OfficeLayout.standSpots(place).enumerated() {
                spots.append(
                    Spot(
                        name: "\(place) \(index)", grid: spot.point, facing: spot.facing, overlay: spot.overlay,
                        states: [(activity, false)]))
            }
        }
        return spots
    }

    /// One probe character per state at `spot`, measured from the node.
    static func sprites(at spot: Spot) -> [Sprite] {
        let feet = OfficeLayout.grid.point(spot.grid)
        return spot.states.map { activity, atDesk in
            let probe = SalarymanNode(project: "probe", session: "probe", name: worstName)
            probe.setFacing(spot.facing)
            probe.setOverlay(spot.overlay)
            probe.apply(activity, reduceMotion: true, atDesk: atDesk)
            let shift = { (rect: CGRect) in rect.offsetBy(dx: feet.x, dy: feet.y) }
            return Sprite(
                label: "\(spot.name) (\(activity.code)\(atDesk ? " at desk" : ""))",
                body: shift(OfficeOverlapTests.body(of: probe)),
                overlays: [("plate", shift(probe.plateFrame))] + probe.bubbleFrames.map { ("bubble", shift($0)) })
        }
    }

    static func spotName(_ sprite: Sprite) -> Substring {
        sprite.label.prefix { $0 != "(" }
    }

    // MARK: Checks

    /// Own plate vs own bubble, the canvas, signs.
    static func checkAlone(_ sprite: Sprite, texts: [(String, CGRect)], into problems: inout Set<String>) {
        let canvas = CGRect(origin: .zero, size: OfficeLayout.canvas)
        for overlay in sprite.overlays where !canvas.contains(overlay.rect.insetBy(dx: 0.01, dy: 0.01)) {
            problems.insert("\(sprite.label): \(overlay.part) off the canvas")
        }
        for plate in sprite.overlays where plate.part == "plate" {
            for bubble in sprite.overlays where bubble.part == "bubble" {
                if OfficeOverlapTests.intersects(plate.rect, bubble.rect) {
                    problems.insert("\(sprite.label): bubble covers its own plate")
                }
            }
        }
        for part in sprite.all {
            for (text, rect) in texts where OfficeOverlapTests.intersects(part.rect, rect) {
                problems.insert("\(sprite.label): \(part.part) covers \(text)")
            }
        }
    }

    /// Plates and bubbles of either one vs everything of the other (two bodies may overlap: depth).
    static func check(_ lhs: Sprite, _ rhs: Sprite, into problems: inout Set<String>) {
        for mine in lhs.all {
            for theirs in rhs.all where mine.part != "body" || theirs.part != "body" {
                if OfficeOverlapTests.intersects(mine.rect, theirs.rect) {
                    problems.insert("\(lhs.label) \(mine.part) × \(rhs.label) \(theirs.part)")
                }
            }
        }
    }

    // MARK: Signs and furniture

    /// The bucho's desk labels and the bottom signs, at their widest.
    static func officeTexts() -> [(String, CGRect)] {
        let desk = BuchoDeskNode()
        var texts = desk.children.compactMap { child -> (String, CGRect)? in
            guard let label = child as? SKLabelNode else { return nil }
            return (label.text ?? "", label.frame.offsetBy(dx: desk.position.x, dy: desk.position.y))
        }
        texts.append(sign("+99 in the break room", at: OfficeLayout.overflowSign))
        texts.append(sign("待合室 · 99 waiting", at: OfficeLayout.waitingSign))
        return texts
    }

    static func waitingRoomTexts() -> [(String, CGRect)] {
        let scene = WaitingRoomScene()
        var texts: [(String, CGRect)] = []
        scene.enumerateChildNodes(withName: "//*") { node, _ in
            guard let label = node as? SKLabelNode, let text = label.text, !text.isEmpty,
                OfficeOverlapTests.isVisible(label)
            else { return }
            texts.append((text, OfficeOverlapTests.frame(label, in: scene)))
        }
        let more = WaitingRoomLayout.grid.point(WaitingRoomLayout.moreSign)
        texts.append(sign("+99 more", at: more))
        texts.append(sign("2F 待合室 · 99 waiting", at: CGPoint(x: 70, y: 14)))
        return texts
    }

    static func sign(_ text: String, at point: CGPoint) -> (String, CGRect) {
        let label = PlaceholderArt.label(text, size: 8, color: .white, bold: true)
        return (text, label.frame.offsetBy(dx: point.x, dy: point.y))
    }

    /// Tiles from a point to a footprint's edge (0 inside it).
    static func distance(from point: CGPoint, to footprint: Footprint) -> CGFloat {
        let dx = max(abs(point.x - footprint.center.x) - footprint.size.width / 2, 0)
        let dy = max(abs(point.y - footprint.center.y) - footprint.size.height / 2, 0)
        return hypot(dx, dy)
    }
}
