import KaishaCore
import SpriteKit
import XCTest

@testable import Kaisha

/// No sprite covers another: the office and the waiting room as the scenes actually draw them,
/// at every second of the full-house timeline (12 desks, break room, waiting room, every state,
/// every prop crowded) and the all-states timeline.
///
/// Not fine: a plate or bubble covering another character, plate, bubble or sign; text drawn
/// under a prop or character; two characters on one spot. Fine: depth that's meant to be there
/// (a character behind their own desk, a monitor on a desk). Sessions walking out to the
/// elevator are skipped: they fade out in the doorway (`OfficeLayoutOverlapTests` checks the
/// doorway itself is clear).
@MainActor
final class OfficeOverlapTests: XCTestCase {
    func testOfficeFullHouseNeverOverlaps() throws {
        try assertTimelineHasNoOverlaps("full-house")
    }

    func testOfficeAllStatesNeverOverlaps() throws {
        try assertTimelineHasNoOverlaps("all-states")
    }

    func testWaitingRoomFullNeverOverlaps() throws {
        let timeline = try Self.timeline("full-house")
        let waiting = timeline.snapshot(at: 10, now: SnapshotTests.now).waitingRoom
        XCTAssertGreaterThan(waiting.count, 9, "the full house should overflow the waiting room's nine seats")
        let scene = WaitingRoomScene()
        scene.apply(waiting, removeAfterHours: 48, reduceMotion: true)
        let problems = Self.overlaps(in: scene)
        XCTAssert(problems.isEmpty, "Waiting room overlaps:\n" + problems.sorted().joined(separator: "\n"))
    }

    private func assertTimelineHasNoOverlaps(
        _ name: String, file: StaticString = #filePath, line: UInt = #line
    )
        throws
    {
        let timeline = try Self.timeline(name)
        let scene = OfficeScene()
        var problems: [String: TimeInterval] = [:]
        for second in 0..<Int(timeline.duration.rounded(.up)) {
            let time = TimeInterval(second)
            scene.apply(timeline.snapshot(at: time, now: SnapshotTests.now), reduceMotion: true)
            for problem in Self.overlaps(in: scene) where problems[problem] == nil { problems[problem] = time }
        }
        let report = problems.sorted { ($0.value, $0.key) < ($1.value, $1.key) }
            .map { "\(Int($0.value)) s: \($0.key)" }
        XCTAssert(
            problems.isEmpty, "\(name): \(problems.count) overlaps:\n" + report.prefix(60).joined(separator: "\n"),
            file: file, line: line)
    }

    static func timeline(_ name: String) throws -> SimulatorTimeline {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Simulator/\(name).json")
        return try SimulatorTimeline.parse(Data(contentsOf: url))
    }

    // MARK: What a scene draws

    enum Part: String {
        case body, plate, bubble, text, prop
    }

    /// One drawn rect in scene coordinates, with its global z.
    struct Drawn {
        let owner: String
        let part: Part
        let rect: CGRect
        let z: CGFloat
    }

    /// A character as drawn: its plate text, feet and parts.
    struct Character {
        let name: String
        let feet: CGPoint
        let parts: [Drawn]

        var overlays: [Drawn] { parts.filter { $0.part != .body } }
    }

    /// Every overlap in `scene` (see the class comment), as readable sentences.
    static func overlaps(in scene: SKScene) -> [String] {
        let characters = characters(in: scene, includeLeavers: false)
        var problems = overlayProblems(characters, in: scene)
        for (index, character) in characters.enumerated() {
            for other in characters[(index + 1)...] {
                let distance = gridDistance(character.feet, other.feet)
                if distance < 0.5 {
                    problems.append(
                        "\(character.name) and \(other.name) stand on one spot (\(String(format: "%.2f", distance)) tiles)"
                    )
                }
            }
        }
        return problems
    }

    /// The characters on screen: not hidden and not fading out (a leaver in the doorway).
    /// `includeLeavers: false` also skips everyone walking out (the reduce-motion checks).
    /// `bob`: room for the bubble's 1.5-pt bob when it isn't running (Reduce Motion renders).
    static func characters(in scene: SKScene, includeLeavers: Bool, bob: CGFloat = 1.5) -> [Character] {
        scene.children.compactMap { node -> Character? in
            guard let character = node as? SalarymanNode, !character.isHidden, character.alpha >= 0.99,
                includeLeavers || character.activityCode != "leaving"
            else { return nil }
            let name = plateText(character) ?? "?"
            return Character(
                name: name, feet: character.position, parts: parts(of: character, named: name, bob: bob, in: scene))
        }
    }

    /// Plate and bubble rules for these characters: the canvas, their own plate, signs, props in
    /// front, and every other character's body, plate and bubble.
    static func overlayProblems(_ characters: [Character], in scene: SKScene) -> [String] {
        let props = scene.children.compactMap { node -> Drawn? in
            guard node is PropNode || node is DeskNode || node is BuchoDeskNode else { return nil }
            return Drawn(owner: "\(type(of: node))", part: .prop, rect: painted(node), z: globalZ(node))
        }
        let texts = signs(in: scene)
        let canvas = CGRect(origin: .zero, size: scene.size)
        var problems: [String] = []
        for (index, character) in characters.enumerated() {
            problems += alone(character, canvas: canvas, texts: texts, props: props)
            for other in characters[(index + 1)...] { problems += pair(character, other) }
        }
        return problems
    }

    /// Visible text that isn't a character's plate or bubble: signs, the bucho's desk, 受付.
    static func signs(in scene: SKScene) -> [Drawn] {
        var texts: [Drawn] = []
        scene.enumerateChildNodes(withName: "//*") { node, _ in
            guard let label = node as? SKLabelNode, let text = label.text, !text.isEmpty, isVisible(label),
                !hasAncestor(label, ofType: SalarymanNode.self)
            else { return }
            texts.append(Drawn(owner: "“\(text)”", part: .text, rect: frame(label, in: scene), z: globalZ(label)))
        }
        return texts
    }

    /// One character against the canvas, its own plate, the signs and the props in front of it.
    static func alone(_ character: Character, canvas: CGRect, texts: [Drawn], props: [Drawn]) -> [String] {
        var problems: [String] = []
        let overlays = character.overlays
        for overlay in overlays where !canvas.contains(overlay.rect.insetBy(dx: 0.01, dy: 0.01)) {
            problems.append("\(character.name)'s \(overlay.part.rawValue) is off the canvas")
        }
        for plate in overlays where plate.part == .plate {
            for bubble in overlays where bubble.part == .bubble && intersects(plate.rect, bubble.rect) {
                problems.append("\(character.name)'s bubble covers its own plate")
            }
        }
        for part in character.parts {
            for text in texts where intersects(part.rect, text.rect) {
                problems.append("\(character.name)'s \(part.part.rawValue) covers the sign \(text.owner)")
            }
        }
        for overlay in overlays {
            for prop in props where intersects(overlay.rect, prop.rect) && prop.z >= overlay.z {
                problems.append("\(character.name)'s \(overlay.part.rawValue) is hidden behind a \(prop.owner)")
            }
        }
        return problems
    }

    /// Two characters: plates and bubbles never over the other's anything (bodies may overlap: depth).
    static func pair(_ lhs: Character, _ rhs: Character) -> [String] {
        var problems: [String] = []
        for mine in lhs.parts {
            for theirs in rhs.parts where mine.part != .body || theirs.part != .body {
                guard intersects(mine.rect, theirs.rect) else { continue }
                problems.append("\(lhs.name)'s \(mine.part.rawValue) overlaps \(rhs.name)'s \(theirs.part.rawValue)")
            }
        }
        return problems
    }

    /// Body, plate and bubble of a character, in scene coordinates.
    static func parts(of character: SalarymanNode, named name: String, bob: CGFloat, in scene: SKScene) -> [Drawn] {
        let origin = character.position
        let z = globalZ(character)
        var parts = [
            Drawn(owner: name, part: .body, rect: body(of: character).offsetBy(dx: origin.x, dy: origin.y), z: z)
        ]
        for child in character.children {
            guard isVisible(child) else { continue }
            if let bubble = child as? BubbleNode {
                // Box and tail separately (the bubble bobs up 1.5 pt), else the whole bubble.
                let pieces = bubble.children.filter { $0.name == "box" || $0.name == "tail" }
                let frames =
                    pieces.isEmpty
                    ? [painted(bubble)]
                    : pieces.map {
                        painted($0).offsetBy(dx: bubble.position.x, dy: bubble.position.y)
                    }
                for frame in frames where !frame.isNull {
                    var raised = frame.offsetBy(dx: origin.x, dy: origin.y)
                    raised.size.height += bob
                    parts.append(Drawn(owner: name, part: .bubble, rect: raised, z: globalZ(bubble)))
                }
            } else if let plate = child as? SKShapeNode, plate.children.contains(where: { $0 is SKLabelNode }) {
                parts.append(
                    Drawn(
                        owner: name, part: .plate, rect: painted(plate).offsetBy(dx: origin.x, dy: origin.y),
                        z: globalZ(plate)))
            }
        }
        return parts
    }
}
