import AppKit
import KaishaCore
import SpriteKit

/// Where everything sits on the waiting-room floor (2F 待合室, FR-32). Same 480×320 canvas and
/// grid as the office, so final art can share its tile sizes (docs/art/prompt-guide.md §5.4).
///
/// Benches line the walls like the office's desk islands, so every sleeper's plate and "Zzz"
/// sit on a wall and never cover another sleeper (`OfficeOverlapTests`).
enum WaitingRoomLayout {
    static let grid = OfficeLayout.grid

    /// A bench along the window wall (long side along the columns) or turned along the left wall.
    struct Bench {
        let center: CGPoint
        let alongColumns: Bool

        var size: CGSize { alongColumns ? CGSize(width: 2.5, height: 0.42) : CGSize(width: 0.42, height: 2.5) }
    }

    /// Two benches end to end under the windows and one along the left wall; each seats three,
    /// one tile apart, on its front edge (drawn in front of the bench, with the backrest behind).
    static let benches: [Bench] = [
        Bench(center: CGPoint(x: 2.45, y: 0.35), alongColumns: true),
        Bench(center: CGPoint(x: 5.45, y: 0.35), alongColumns: true),
        Bench(center: CGPoint(x: 0.35, y: 2.5), alongColumns: false),
    ]

    /// A seat: where the sleeper sits, which way they face, where their plate and bubble go.
    struct Seat {
        let point: CGPoint
        let facing: ScreenFacing
        let overlay: OverlayPlacement
    }

    static let seats: [Seat] = benches.flatMap { bench in
        [-1.0, 0.0, 1.0].map { offset -> Seat in
            bench.alongColumns
                ? Seat(
                    point: CGPoint(x: bench.center.x + offset, y: bench.center.y + 0.14), facing: .southWest,
                    overlay: .aboveRight)
                : Seat(
                    point: CGPoint(x: bench.center.x + 0.14, y: bench.center.y + offset), facing: .southEast,
                    overlay: .aboveLeft)
        }
    }

    // Props: vending machine and water cooler on the left wall by the front, magazine rack and
    // reception counter on the right, a plant at the front.
    static let vendingMachine = Footprint(center: CGPoint(x: 0.4, y: 4.55), size: CGSize(width: 0.5, height: 0.7))
    static let waterCooler = Footprint(center: CGPoint(x: 0.3, y: 3.95), size: CGSize(width: 0.32, height: 0.32))
    static let magazineRack = Footprint(center: CGPoint(x: 6.75, y: 1.6), size: CGSize(width: 0.25, height: 0.6))
    static let reception = Footprint(center: CGPoint(x: 6.0, y: 3.4), size: CGSize(width: 0.6, height: 1.4))
    static let plant = Footprint(center: CGPoint(x: 3.2, y: 4.65), size: CGSize(width: 0.35, height: 0.35))

    /// "+N more" when more sessions wait than there are seats.
    static let moreSign = CGPoint(x: 4.9, y: 4.6)
}

/// The waiting-room floor: quiet sessions doze on benches. Placeholder art in the office's style.
final class WaitingRoomScene: SKScene {
    private var characters: [String: SalarymanNode] = [:]
    private let titleLabel = PlaceholderArt.label("", size: 8, color: PlaceholderArt.shirt, bold: true)
    private let noteLabel = PlaceholderArt.label("", size: 7, color: PlaceholderArt.shirt)
    private let moreLabel = PlaceholderArt.label("", size: 8, color: PlaceholderArt.ink, bold: true)
    private let emptyLabel = PlaceholderArt.label("No one is waiting", size: 11, color: PlaceholderArt.ink, bold: true)

    override init(size: CGSize) {
        super.init(size: size)
        scaleMode = .aspectFit
        anchorPoint = .zero
        backgroundColor = NSColor(hex: 0x3A332D)
        buildFloor()
    }

    convenience override init() {
        self.init(size: OfficeLayout.canvas)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Seats the first nine waiting sessions (longest-quiet first); the rest are "+N more".
    func apply(_ waiting: [SessionState], removeAfterHours: Int, reduceMotion: Bool) {
        let seated = Array(waiting.prefix(WaitingRoomLayout.seats.count))
        let ids = Set(seated.map(\.id))
        for (id, node) in characters where !ids.contains(id) {
            node.removeFromParent()
            characters[id] = nil
        }
        for (index, session) in seated.enumerated() {
            let seat = WaitingRoomLayout.seats[index]
            let node =
                characters[session.id]
                ?? {
                    let node = SalarymanNode(project: session.project, session: session.id, name: session.plateLabel)
                    addChild(node)
                    characters[session.id] = node
                    return node
                }()
            node.place(at: WaitingRoomLayout.grid.point(seat.point))
            // Sit on top of this bench: end seats would otherwise sort behind their own bench
            // (isometric depth is measured at the bench's center).
            let bench = WaitingRoomLayout.benches[index / 3]
            node.zPosition = IsoGrid.depth(WaitingRoomLayout.grid.point(bench.center)) + 1 + CGFloat(index % 3) * 0.01
            node.setFacing(seat.facing)
            node.setOverlay(seat.overlay)
            node.apply(.napping, reduceMotion: reduceMotion)
        }
        let extra = waiting.count - seated.count
        moreLabel.text = extra > 0 ? "+\(extra) more" : ""
        emptyLabel.isHidden = !waiting.isEmpty
        titleLabel.text = waiting.isEmpty ? "2F 待合室" : "2F 待合室 · \(waiting.count) waiting"
        noteLabel.text = removeAfterHours > 0 ? "Leaves after \(removeAfterHours) h here" : ""
    }

    // MARK: Static floor

    private func buildFloor() {
        let grid = WaitingRoomLayout.grid
        let floor = SKNode()
        floor.zPosition = -100
        for column in 0..<grid.columns {
            for row in 0..<grid.rows {
                let tile = SKShapeNode(path: grid.tilePath(column: column, row: row))
                tile.fillColor = (column + row).isMultiple(of: 2) ? Self.carpetA : Self.carpetB
                tile.strokeColor = Self.carpetB.blended(withFraction: 0.3, of: .black) ?? .clear
                tile.lineWidth = 0.5
                tile.isAntialiased = false
                floor.addChild(tile)
            }
        }
        addChild(floor)
        buildWalls(grid)
        buildProps()

        titleLabel.position = CGPoint(x: 70, y: 14)
        noteLabel.position = CGPoint(x: OfficeLayout.canvas.width - 80, y: 14)
        moreLabel.position = grid.point(WaitingRoomLayout.moreSign)
        emptyLabel.position = CGPoint(x: OfficeLayout.canvas.width / 2, y: OfficeLayout.canvas.height / 2 - 30)
        for label in [titleLabel, noteLabel, moreLabel, emptyLabel] {
            label.zPosition = 2_000
            addChild(label)
        }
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
                [left, back, up(back, lift), up(left, lift)], fill: Self.wallLeft, stroke: PlaceholderArt.windowFrame))
        walls.addChild(
            PlaceholderArt.polygon(
                [back, right, up(right, lift), up(back, lift)], fill: Self.wallRight,
                stroke: PlaceholderArt.windowFrame))
        // Two tall windows on the right wall.
        for start in [1.2, 3.6] as [CGFloat] {
            let a = grid.point(start, 0)
            let b = grid.point(start + 1.6, 0)
            walls.addChild(
                PlaceholderArt.polygon(
                    [up(a, 30), up(b, 30), up(b, 80), up(a, 80)], fill: PlaceholderArt.window,
                    stroke: PlaceholderArt.windowFrame))
        }
        // The elevator you arrive by (same shaft as the office), with the floor sign above it.
        let doorTop = grid.point(0, OfficeLayout.elevatorDoor.lowerBound)
        let doorBottom = grid.point(0, OfficeLayout.elevatorDoor.upperBound)
        walls.addChild(
            PlaceholderArt.polygon(
                [doorTop, doorBottom, up(doorBottom, 58), up(doorTop, 58)], fill: PlaceholderArt.elevator,
                stroke: PlaceholderArt.windowFrame))
        let sign = PlaceholderArt.label("2F", size: 8, color: PlaceholderArt.ink, bold: true)
        sign.position = up(grid.point(0, WaitingRoomScene.floorSignRow), 68)
        walls.addChild(sign)
        addChild(walls)
    }

    private func buildProps() {
        let grid = WaitingRoomLayout.grid
        func place(_ node: SKNode, at point: CGPoint) {
            node.position = grid.point(point)
            node.zPosition = IsoGrid.depth(node.position)
            addChild(node)
        }
        for bench in WaitingRoomLayout.benches {
            let node = SKNode()
            node.addChild(PlaceholderArt.isoPrism(center: bench.center, size: bench.size, height: 9))
            // The backrest runs along the wall side of the seat.
            let backCenter =
                bench.alongColumns
                ? CGPoint(x: bench.center.x, y: bench.center.y - 0.17)
                : CGPoint(x: bench.center.x - 0.17, y: bench.center.y)
            let backSize = bench.alongColumns ? CGSize(width: 2.5, height: 0.08) : CGSize(width: 0.08, height: 2.5)
            let backrest = PlaceholderArt.isoPrism(center: backCenter, size: backSize, height: 20)
            let offset = (grid.point(backCenter), grid.point(bench.center))
            backrest.position = CGPoint(x: offset.0.x - offset.1.x, y: offset.0.y - offset.1.y)
            node.addChild(backrest)
            place(node, at: bench.center)
        }
        let vending = WaitingRoomLayout.vendingMachine
        place(
            PlaceholderArt.isoPrism(center: vending.center, size: vending.size, height: 46, colors: Self.vending),
            at: vending.center)
        let cooler = WaitingRoomLayout.waterCooler
        place(
            PlaceholderArt.isoPrism(center: cooler.center, size: cooler.size, height: 30, colors: .steel),
            at: cooler.center)
        let rack = WaitingRoomLayout.magazineRack
        place(PlaceholderArt.isoPrism(center: rack.center, size: rack.size, height: 22), at: rack.center)
        let reception = WaitingRoomLayout.reception
        let counter = SKNode()
        counter.addChild(PlaceholderArt.isoPrism(center: reception.center, size: reception.size, height: 24))
        let ticket = PlaceholderArt.label("受付", size: 7, color: PlaceholderArt.ink, bold: true)
        ticket.position = CGPoint(x: 0, y: 30)
        counter.addChild(ticket)
        place(counter, at: reception.center)
        let pot = WaitingRoomLayout.plant
        let plant = SKNode()
        plant.addChild(PlaceholderArt.isoPrism(center: pot.center, size: pot.size, height: 12))
        let leaves = SKShapeNode(circleOfRadius: 11)
        leaves.fillColor = Self.leaf
        leaves.strokeColor = PlaceholderArt.outline
        leaves.position = CGPoint(x: 0, y: 22)
        plant.addChild(leaves)
        place(plant, at: pot.center)
    }

    /// The floor sign ("2F") sits above the elevator door.
    static let floorSignRow: CGFloat = (OfficeLayout.elevatorDoor.lowerBound + OfficeLayout.elevatorDoor.upperBound) / 2

    // Lounge colors: warmer and greener than the office, so the two floors read apart.
    private static let carpetA = NSColor(hex: 0x9AA48C)
    private static let carpetB = NSColor(hex: 0x919B83)
    private static let wallLeft = NSColor(hex: 0xD8CFBE)
    private static let wallRight = NSColor(hex: 0xE7DFCF)
    private static let leaf = NSColor(hex: 0x4F7D4A)
    // Navy, not red: red, amber and green are reserved for status signals (art guide).
    @MainActor private static let vending = PlaceholderArt.PrismColors(
        top: NSColor(hex: 0xD9D9D9), left: NSColor(hex: 0x3E5C8A), right: NSColor(hex: 0x2F4870))
}
