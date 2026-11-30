import AppKit
import KaishaCore
import SpriteKit

/// The isometric office (480×320 canvas, integer-scaled by the panel). PRD FR-18, §9.5.
final class OfficeScene: SKScene {
    private var deskNodes: [DeskNode] = []
    private var props: [AnimationClip.Place: PropNode] = [:]
    private var characters: [String: SalarymanNode] = [:]
    /// An office window (city view) and where its slice of the skyline panorama starts.
    private struct WindowPane {
        let node: SKShapeNode
        let xOffset: Int
        let size: CGSize
    }

    private var windows: [WindowPane] = []
    private var skyline: Skyline?
    private var skyPhase: SkyPhase?
    private var lastSkyCheck: TimeInterval = 0
    /// Pins the sky to one moment instead of the local clock (snapshots), read in `skyCalendar`.
    var pinnedSkyDate: Date? {
        didSet { refreshSky() }
    }
    var skyCalendar: Calendar = .current
    private let dimmer = SKShapeNode(rectOf: OfficeLayout.canvas)
    private let emptyLabel = PlaceholderArt.label("No one's at work yet", size: 11, color: .white, bold: true)
    private let hintLabel = PlaceholderArt.label("", size: 8, color: .white)
    private let overflowLabel = PlaceholderArt.label("", size: 8, color: PlaceholderArt.ink, bold: true)
    /// The waiting room sign (FR-32): empty, so invisible, while no one is waiting.
    private let waitingLabel = PlaceholderArt.label("", size: 8, color: PlaceholderArt.shirt, bold: true)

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

    override func update(_ currentTime: TimeInterval) {
        PerfTrace.firstFrame()
        // The sky follows the local clock; checking twice a minute is plenty (and free when paused).
        if currentTime - lastSkyCheck >= 30 {
            lastSkyCheck = currentTime
            refreshSky()
        }
    }

    /// Repaints the window views when the local clock moves to a new sky (day / dusk / night).
    func refreshSky(at date: Date = .now) {
        var phase = Skyline.phase(at: pinnedSkyDate ?? date, calendar: skyCalendar)
        #if DEBUG
            phase = DebugRender.forcedSkyPhase ?? phase
        #endif
        guard phase != skyPhase, let skyline else { return }
        skyPhase = phase
        for window in windows {
            guard
                let texture = SkylineArt.texture(
                    phase: phase, city: skyline, xOffset: window.xOffset, size: window.size)
            else { continue }
            window.node.fillColor = .white
            window.node.fillTexture = texture
        }
    }

    /// Where each seated session will be (scene coordinates, feet), for the SwiftUI hit layer.
    func hotspots() -> [(id: String, point: CGPoint)] {
        characters.map { ($0.key, $0.value.target ?? $0.value.position) }
    }

    func apply(
        _ snapshot: OfficeSnapshot, reduceMotion: Bool, displayName: (SessionState) -> String = { $0.plateLabel }
    ) {
        let seated = snapshot.seated.filter { $0.deskIndex != nil }
        let liveIds = Set(seated.map(\.id))
        let waitingIds = Set(snapshot.waitingRoom.map(\.id))
        let elevator = OfficeLayout.grid.point(OfficeLayout.elevator.x, OfficeLayout.elevator.y)
        for (id, node) in characters where !liveIds.contains(id) {
            characters[id] = nil
            if waitingIds.contains(id), !reduceMotion {
                // Off to the waiting room: walk to the elevator, then fade out.
                node.move(to: elevator, reduceMotion: false) { [weak node] in
                    node?.run(.sequence([.fadeOut(withDuration: 0.3), .removeFromParent()]))
                }
            } else {
                node.removeFromParent()
            }
        }

        var occupants: [Int: SessionState] = [:]
        for session in seated {
            if let desk = session.deskIndex { occupants[desk] = session }
        }
        for (index, desk) in deskNodes.enumerated() {
            desk.update(occupant: occupants[index])
        }

        // Sessions sharing a place (bucho queue, copier, …) line up by how long they've waited.
        var queues: [AnimationClip.Place: [String]] = [:]
        for session in seated.sorted(by: { $0.activitySince < $1.activitySince }) {
            queues[AnimationCatalog.clip(for: session.activity).place, default: []].append(session.id)
        }

        for session in seated {
            guard let desk = session.deskIndex, desk < OfficeLayout.slots.count else { continue }
            let slot = OfficeLayout.slots[desk]
            let seat = OfficeLayout.seat(forDesk: desk)
            let node = character(for: session, seat: seat, elevator: elevator)
            node.setName(displayName(session))
            let place = AnimationCatalog.clip(for: session.activity).place
            let index = queues[place]?.firstIndex(of: session.id) ?? 0
            // A full place (more sessions than spots) leaves the rest waiting at their desks.
            let spot = OfficeLayout.standSpot(place, index: index)
            node.apply(session.activity, reduceMotion: reduceMotion, atDesk: place != .desk && spot == nil)
            PerfTrace.activity("sprite", session: session.id, code: session.activity.code)
            send(node, for: session, slot: slot, to: place == .elevator ? nil : spot, reduceMotion: reduceMotion)
        }

        for (place, prop) in props {
            prop.setRunning(!(queues[place]?.isEmpty ?? true), reduceMotion: reduceMotion)
        }

        updateOverlays(snapshot)
    }

    /// Walks a character to its stand spot, its desk, or in and out of the elevator, facing the
    /// right way with its plate and bubble placed for where it ends up.
    private func send(
        _ node: SalarymanNode, for session: SessionState, slot: DeskSlot, to spot: StandSpot?, reduceMotion: Bool
    ) {
        let seat = OfficeLayout.grid.point(slot.seat)
        let elevator = OfficeLayout.grid.point(OfficeLayout.elevator)
        if session.activity == .leaving {
            node.setOverlay(OfficeLayout.standSpot(.elevator, index: 0)?.overlay ?? slot.overlay)
            node.setFacing(walkFacing(from: node.position, to: elevator, away: true))
            node.move(to: elevator, reduceMotion: reduceMotion) { [weak node] in
                node?.run(.fadeOut(withDuration: 0.3))
            }
        } else if let spot {
            node.setOverlay(spot.overlay)
            node.setFacing(spot.facing)
            node.move(to: OfficeLayout.grid.point(spot.point), reduceMotion: reduceMotion)
        } else {
            // At the desk; arriving sessions walk out of the elevator to it first.
            node.setOverlay(slot.overlay)
            if session.activity == .arriving {
                node.setFacing(walkFacing(from: node.position, to: seat, away: false))
            }
            node.move(to: seat, reduceMotion: reduceMotion) { [weak node] in
                node?.setFacing(slot.facing)
            }
        }
    }

    /// Walk strips face SW (toward the viewer) or NE (away); mirroring turns them SE / NW.
    private func walkFacing(from start: CGPoint, to end: CGPoint, away: Bool) -> ScreenFacing {
        let right = end.x > start.x
        return away ? (right ? .northEast : .northWest) : (right ? .southEast : .southWest)
    }

    private func character(for session: SessionState, seat: CGPoint, elevator: CGPoint) -> SalarymanNode {
        if let existing = characters[session.id] { return existing }
        let node = SalarymanNode(project: session.project, session: session.id, name: session.plateLabel)
        node.place(at: session.activity == .arriving ? elevator : seat)
        addChild(node)
        characters[session.id] = node
        return node
    }

    private func updateOverlays(_ snapshot: OfficeSnapshot) {
        let empty = snapshot.atWork.isEmpty
        dimmer.isHidden = !empty
        emptyLabel.isHidden = !empty
        hintLabel.isHidden = !empty
        hintLabel.text =
            if !snapshot.waitingRoom.isEmpty {
                "Everyone is in the waiting room. Any activity brings them back."
            } else if snapshot.health.missingRoots.isEmpty {
                "Start a Claude Code session and it will take a desk."
            } else {
                "Claude Code's data folder wasn't found. See Diagnostics."
            }
        overflowLabel.text = snapshot.overflow.isEmpty ? "" : "+\(snapshot.overflow.count) in the break room"
        waitingLabel.text = snapshot.waitingRoom.isEmpty ? "" : "待合室 · \(snapshot.waitingRoom.count) waiting"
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
        props = [
            .copier: PropNode(kind: .copier), .filing: PropNode(kind: .filingCabinet),
            .shredder: PropNode(kind: .shredder), .timeClock: PropNode(kind: .timeClock),
        ]
        props.values.forEach(addChild)
        deskNodes = OfficeLayout.slots.map { DeskNode(slot: $0) }
        deskNodes.forEach(addChild)

        overflowLabel.position = OfficeLayout.overflowSign
        overflowLabel.zPosition = 2_000
        addChild(overflowLabel)
        waitingLabel.position = OfficeLayout.waitingSign
        waitingLabel.zPosition = 2_000
        addChild(waitingLabel)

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

        buildWindows(on: walls, grid: grid)

        // Elevator door on the left wall, in the back corner.
        let doorTop = grid.point(0, OfficeLayout.elevatorDoor.lowerBound)
        let doorBottom = grid.point(0, OfficeLayout.elevatorDoor.upperBound)
        walls.addChild(
            PlaceholderArt.polygon(
                [doorTop, doorBottom, up(doorBottom, 58), up(doorTop, 58)], fill: PlaceholderArt.elevator,
                stroke: PlaceholderArt.windowFrame))

        // Wall clock (rate limits) on the left wall.
        let clock = SKShapeNode(circleOfRadius: 7)
        clock.fillColor = .white
        clock.strokeColor = PlaceholderArt.ink
        clock.position = up(grid.point(0, OfficeLayout.wallClockRow), 70)
        walls.addChild(clock)
        addChild(walls)
        refreshSky()
    }

    /// Windows (city view) on the right wall; `refreshSky` paints the skyline into them.
    private func buildWindows(on walls: SKNode, grid: IsoGrid) {
        func up(_ point: CGPoint, _ height: CGFloat) -> CGPoint { CGPoint(x: point.x, y: point.y + height) }
        var panes: [(node: SKShapeNode, box: CGRect)] = []
        for index in 0..<3 {
            let start = CGFloat(index) * 2 + 0.8
            let a = grid.point(start, 0)
            let b = grid.point(start + 1.4, 0)
            let pane = PlaceholderArt.polygon(
                [up(a, 34), up(b, 34), up(b, 78), up(a, 78)], fill: PlaceholderArt.window,
                stroke: PlaceholderArt.windowFrame)
            walls.addChild(pane)
            panes.append((pane, pane.path?.boundingBoxOfPath ?? .zero))
        }
        let minX = panes.map(\.box.minX).min() ?? 0
        let maxX = panes.map(\.box.maxX).max() ?? 0
        let tallest = panes.map(\.box.height).max() ?? 0
        windows = panes.map {
            WindowPane(node: $0.node, xOffset: Int(($0.box.minX - minX).rounded()), size: $0.box.size)
        }
        skyline = Skyline(width: Int((maxX - minX).rounded(.up)), height: Int(tallest.rounded(.up)))
    }
}
