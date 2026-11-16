import AppKit
import KaishaCore
import SpriteKit

/// The isometric office (480×320 canvas, integer-scaled by the panel). PRD FR-18, §9.5.
final class OfficeScene: SKScene {
    private var deskNodes: [DeskNode] = []
    private var characters: [String: SalarymanNode] = [:]
    private let dimmer = SKShapeNode(rectOf: OfficeLayout.canvas)
    private let emptyLabel = PlaceholderArt.label("No one's at work yet", size: 11, color: .white, bold: true)
    private let hintLabel = PlaceholderArt.label("", size: 8, color: .white)
    private let overflowLabel = PlaceholderArt.label("", size: 8, color: PlaceholderArt.ink, bold: true)

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .aspectFit
        anchorPoint = .zero
        backgroundColor = NSColor(hex: 0x3A332D)
        buildOffice()
    }

    convenience override init() {
        self.init(size: OfficeLayout.canvas)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    // MARK: Updates

    func apply(_ snapshot: OfficeSnapshot, reduceMotion: Bool) {
        let seated = snapshot.seated.filter { $0.deskIndex != nil }
        let liveIds = Set(seated.map(\.id))
        for (id, node) in characters where !liveIds.contains(id) {
            node.removeFromParent()
            characters[id] = nil
        }

        var occupants: [Int: SessionState] = [:]
        for session in seated {
            if let desk = session.deskIndex { occupants[desk] = session }
        }
        for (index, desk) in deskNodes.enumerated() {
            desk.update(occupant: occupants[index])
        }

        let requesters =
            seated
            .filter { if case .needsPermission = $0.activity { true } else { false } }
            .sorted { $0.activitySince < $1.activitySince }
            .map(\.id)
        let elevator = OfficeLayout.grid.point(OfficeLayout.elevator.x, OfficeLayout.elevator.y)

        for session in seated {
            guard let desk = session.deskIndex, desk < OfficeLayout.slots.count else { continue }
            let slot = OfficeLayout.slots[desk]
            let seat = OfficeLayout.seat(forDesk: desk)
            let node = character(for: session, seat: seat, elevator: elevator)
            node.setName(session.plateLabel)
            node.apply(session.activity, reduceMotion: reduceMotion)
            switch session.activity {
            case .needsPermission:
                let spot = requesters.firstIndex(of: session.id) ?? 0
                node.setFacingAway(false)
                node.move(to: OfficeLayout.buchoQueueSpot(spot), reduceMotion: reduceMotion)
            case .leaving:
                node.setFacingAway(false)
                node.move(to: elevator, reduceMotion: reduceMotion) { [weak node] in
                    node?.run(.fadeOut(withDuration: 0.3))
                }
            default:
                node.move(to: seat, reduceMotion: reduceMotion) { [weak node] in
                    node?.setFacingAway(slot.facingAway)
                }
            }
        }

        updateOverlays(snapshot)
    }

    private func character(for session: SessionState, seat: CGPoint, elevator: CGPoint) -> SalarymanNode {
        if let existing = characters[session.id] { return existing }
        let node = SalarymanNode(project: session.project, name: session.plateLabel)
        node.place(at: session.activity == .arriving ? elevator : seat)
        addChild(node)
        characters[session.id] = node
        return node
    }

    private func updateOverlays(_ snapshot: OfficeSnapshot) {
        let empty = snapshot.isEmpty
        dimmer.isHidden = !empty
        emptyLabel.isHidden = !empty
        hintLabel.isHidden = !empty
        hintLabel.text =
            snapshot.health.missingRoots.isEmpty
            ? "Start a Claude Code session and it will take a desk."
            : "Claude Code data not found in ~/.claude"
        overflowLabel.text = snapshot.overflow.isEmpty ? "" : "+\(snapshot.overflow.count) in the break room"
    }

    // MARK: Static office

    private func buildOffice() {
        let grid = OfficeLayout.grid
        let floor = SKNode()
        floor.zPosition = -100
        for column in 0..<grid.columns {
            for row in 0..<grid.rows {
                let tile = SKShapeNode(path: grid.tilePath(column: column, row: row))
                tile.fillColor = (column + row).isMultiple(of: 2) ? PlaceholderArt.carpetA : PlaceholderArt.carpetB
                tile.strokeColor = PlaceholderArt.carpetB.blended(withFraction: 0.3, of: .black) ?? .clear
                tile.lineWidth = 0.5
                tile.isAntialiased = false
                floor.addChild(tile)
            }
        }
        addChild(floor)
        buildWalls(grid)

        addChild(BuchoDeskNode())
        deskNodes = OfficeLayout.slots.map { DeskNode(slot: $0) }
        deskNodes.forEach(addChild)

        overflowLabel.position = CGPoint(x: 70, y: 14)
        overflowLabel.zPosition = 2_000
        addChild(overflowLabel)

        dimmer.position = CGPoint(x: OfficeLayout.canvas.width / 2, y: OfficeLayout.canvas.height / 2)
        dimmer.fillColor = NSColor.black.withAlphaComponent(0.45)
        dimmer.strokeColor = .clear
        dimmer.zPosition = 2_500
        emptyLabel.position = CGPoint(x: OfficeLayout.canvas.width / 2, y: OfficeLayout.canvas.height / 2 + 8)
        emptyLabel.zPosition = 2_600
        hintLabel.position = CGPoint(x: OfficeLayout.canvas.width / 2, y: OfficeLayout.canvas.height / 2 - 10)
        hintLabel.zPosition = 2_600
        [dimmer, emptyLabel, hintLabel].forEach(addChild)
    }

    private func buildWalls(_ grid: IsoGrid) {
        let lift = OfficeLayout.wallHeight
        func up(_ point: CGPoint, _ height: CGFloat) -> CGPoint { CGPoint(x: point.x, y: point.y + height) }
        let back = grid.point(0, 0)
        let left = grid.point(0, CGFloat(grid.rows))
        let right = grid.point(CGFloat(grid.columns), 0)

        let walls = SKNode()
        walls.zPosition = -90
        walls.addChild(
            PlaceholderArt.polygon(
                [left, back, up(back, lift), up(left, lift)], fill: PlaceholderArt.leftWall,
                stroke: PlaceholderArt.windowFrame))
        walls.addChild(
            PlaceholderArt.polygon(
                [back, right, up(right, lift), up(back, lift)], fill: PlaceholderArt.rightWall,
                stroke: PlaceholderArt.windowFrame))

        // Windows (city view) on the right wall.
        for index in 0..<3 {
            let start = CGFloat(index) * 2 + 0.8
            let a = grid.point(start, 0)
            let b = grid.point(start + 1.4, 0)
            walls.addChild(
                PlaceholderArt.polygon(
                    [up(a, 34), up(b, 34), up(b, 78), up(a, 78)], fill: PlaceholderArt.window,
                    stroke: PlaceholderArt.windowFrame))
        }

        // Elevator door on the left wall.
        let doorTop = grid.point(0, OfficeLayout.elevator.y - 0.5)
        let doorBottom = grid.point(0, OfficeLayout.elevator.y + 0.5)
        walls.addChild(
            PlaceholderArt.polygon(
                [doorTop, doorBottom, up(doorBottom, 58), up(doorTop, 58)], fill: PlaceholderArt.elevator,
                stroke: PlaceholderArt.windowFrame))

        // Wall clock (rate limits) on the left wall.
        let clock = SKShapeNode(circleOfRadius: 7)
        clock.fillColor = .white
        clock.strokeColor = PlaceholderArt.ink
        clock.position = up(grid.point(0, 1.6), 70)
        walls.addChild(clock)
        addChild(walls)
    }
}
