import KaishaCore
import Metal
import SpriteKit
import XCTest

@testable import Kaisha

/// No sprite covers another while characters walk: the office plays the full-house and
/// all-states timelines with motion on, stepped 1/15 s at a time through every arrival,
/// departure, trip to a prop or the waiting room and walk back.
///
/// Each frame: no character's footprint (its drawn shadow, 0.15 tiles around the feet) enters a
/// desk or prop or another character's footprint, and the plate and bubble rules of
/// `OfficeOverlapTests` hold for every plate and bubble on screen. A leaver stops counting
/// only once it fades out in the elevator doorway.
@MainActor
final class OfficeWalkTests: XCTestCase {
    static let step: TimeInterval = 1.0 / 15
    /// The drawn shadow (16×6 pt) is a circle of about 0.15 tiles on the floor.
    static let footprint: CGFloat = 0.15

    func testFullHouseWalksNeverOverlap() throws {
        try assertWalksHaveNoOverlaps("full-house")
    }

    func testAllStatesWalksNeverOverlap() throws {
        try assertWalksHaveNoOverlaps("all-states")
    }

    private func assertWalksHaveNoOverlaps(
        _ name: String, file: StaticString = #filePath, line: UInt = #line
    )
        throws
    {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("No Metal device to run the scene") }
        let timeline = try OfficeOverlapTests.timeline(name)
        let scene = OfficeScene()
        // Runs the scene's frames (actions and `update`) without a view or a display.
        let renderer = SKRenderer(device: device)
        renderer.scene = scene
        var problems: [String: TimeInterval] = [:]
        var walks = WalkLog()
        var last: OfficeSnapshot?
        let frames = Int((timeline.duration / Self.step).rounded(.up))
        for frame in 0...frames {
            let time = TimeInterval(frame) * Self.step
            // A clock that moves with the timeline, so unchanged sessions give unchanged snapshots.
            let snapshot = timeline.snapshot(at: time, now: SnapshotTests.now.addingTimeInterval(time))
            if snapshot != last {
                scene.apply(snapshot, reduceMotion: false)
                last = snapshot
            }
            renderer.update(atTime: 1_000 + time)
            for problem in Self.walkProblems(in: scene) where problems[problem] == nil { problems[problem] = time }
            walks.record(scene, at: time)
        }
        // The check means something only if people walked, and nobody waited forever for a clear way.
        XCTAssertGreaterThan(walks.started, 30, "\(name): too few walks to judge", file: file, line: line)
        XCTAssertLessThan(
            walks.longestWait, 12, "\(name): someone waited \(walks.longestWait) s to walk", file: file, line: line)
        print(
            "\(name): \(walks.started) walks, longest wait for a clear way \(String(format: "%.1f", walks.longestWait)) s"
        )
        let report = problems.sorted { ($0.value, $0.key) < ($1.value, $1.key) }
            .map { String(format: "%.2f s: %@", $0.value, $0.key) }
        XCTAssert(
            problems.isEmpty,
            "\(name): \(problems.count) overlaps while walking:\n" + report.prefix(80).joined(separator: "\n"),
            file: file, line: line)
    }

    /// How many walks started, and the longest anyone stood still short of where it was headed
    /// (waiting for a clear way). Measured from positions, so it reads any version of the scene.
    struct WalkLog {
        var started = 0
        var longestWait: TimeInterval = 0
        private var last: [ObjectIdentifier: CGPoint] = [:]
        private var moving = Set<ObjectIdentifier>()
        private var waitingSince: [ObjectIdentifier: TimeInterval] = [:]

        mutating func record(_ scene: SKScene, at time: TimeInterval) {
            for case let node as SalarymanNode in scene.children {
                let id = ObjectIdentifier(node)
                let moved = last[id].map { hypot($0.x - node.position.x, $0.y - node.position.y) > 0.01 } ?? false
                last[id] = node.position
                if moved {
                    if moving.insert(id).inserted { started += 1 }
                    waitingSince[id] = nil
                    continue
                }
                moving.remove(id)
                guard let target = node.target, hypot(target.x - node.position.x, target.y - node.position.y) > 0.5
                else {
                    waitingSince[id] = nil
                    continue
                }
                let since = waitingSince[id] ?? time
                waitingSince[id] = since
                longestWait = max(longestWait, time - since)
            }
        }
    }

    /// Everything wrong in one frame, as sentences without the time.
    static func walkProblems(in scene: SKScene) -> [String] {
        // The bob runs here, so bubbles are measured where they are.
        let characters = OfficeOverlapTests.characters(in: scene, includeLeavers: true, bob: 0)
        var problems: [String] = []
        for (index, character) in characters.enumerated() {
            let feet = floor(character.feet)
            for (name, box) in OfficeLayout.furniture {
                let gap = OfficeLayoutOverlapTests.distance(from: feet, to: box)
                if gap < footprint - 0.005 { problems.append("\(character.name) walks through \(name)") }
            }
            for other in characters[(index + 1)...] {
                let gap = OfficeOverlapTests.gridDistance(character.feet, other.feet)
                if gap < 2 * footprint - 0.005 { problems.append("\(character.name) bumps into \(other.name)") }
            }
        }
        problems += OfficeOverlapTests.overlayProblems(characters, in: scene)
        return problems
    }

    /// Scene point (feet) → grid coordinates.
    static func floor(_ point: CGPoint) -> CGPoint {
        let grid = OfficeLayout.grid
        let u = (point.x - grid.origin.x) / (IsoGrid.tileWidth / 2)
        let v = (grid.origin.y - point.y) / (IsoGrid.tileHeight / 2)
        return CGPoint(x: (u + v) / 2, y: (v - u) / 2)
    }
}
