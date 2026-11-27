import AppKit
import KaishaCore
import SpriteKit

/// Where everything sits on the waiting-room floor (2F 待合室, FR-32). Same 480×320 canvas and
/// grid as the office, so final art can share its tile sizes (docs/art/prompt-guide.md §5.4).
enum WaitingRoomLayout {
    static let grid = OfficeLayout.grid

    /// Three benches, front to back from the windows; each seats three on its front edge (drawn
    /// in front of the bench, with the backrest behind).
    static let benches: [CGPoint] = [CGPoint(x: 3.3, y: 1.5), CGPoint(x: 3.3, y: 2.7), CGPoint(x: 3.3, y: 3.9)]
    static let benchSize = CGSize(width: 2.5, height: 0.42)
    static let seats: [CGPoint] = benches.flatMap { bench in
        [-0.85, 0.0, 0.85].map { CGPoint(x: bench.x + $0, y: bench.y + 0.14) }
    }

    static let vendingMachine = CGPoint(x: 6.35, y: 0.45)
    static let waterCooler = CGPoint(x: 5.45, y: 0.35)
    static let plant = CGPoint(x: 0.5, y: 0.5)
    static let magazineRack = CGPoint(x: 0.3, y: 2.6)
    static let reception = CGPoint(x: 6.0, y: 3.4)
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
            let seat = WaitingRoomLayout.grid.point(WaitingRoomLayout.seats[index])
            let node =
                characters[session.id]
                ?? {
                    let node = SalarymanNode(project: session.project, session: session.id, name: session.plateLabel)
                    addChild(node)
                    characters[session.id] = node
                    return node
                }()
            node.place(at: seat)
            // Sit on top of this bench but behind the next one: left seats would otherwise sort
            // behind their own bench (isometric depth rises to the left).
            let bench = WaitingRoomLayout.benches[index / 3]
            node.zPosition = IsoGrid.depth(WaitingRoomLayout.grid.point(bench)) + 1 + CGFloat(index % 3) * 0.01
            node.setFacingAway(false)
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
        moreLabel.position = grid.point(4.9, 4.6)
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
        // The elevator you arrive by, with the floor sign above it.
        let doorTop = grid.point(0, OfficeLayout.elevator.y - 0.5)
        let doorBottom = grid.point(0, OfficeLayout.elevator.y + 0.5)
        walls.addChild(
            PlaceholderArt.polygon(
                [doorTop, doorBottom, up(doorBottom, 58), up(doorTop, 58)], fill: PlaceholderArt.elevator,
                stroke: PlaceholderArt.windowFrame))
        let sign = PlaceholderArt.label("2F", size: 8, color: PlaceholderArt.ink, bold: true)
        sign.position = up(grid.point(0, OfficeLayout.elevator.y), 68)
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
            node.addChild(PlaceholderArt.isoPrism(center: bench, size: WaitingRoomLayout.benchSize, height: 9))
            let backCenter = CGPoint(x: bench.x, y: bench.y - 0.17)
            let backrest = PlaceholderArt.isoPrism(
                center: backCenter, size: CGSize(width: 2.5, height: 0.08), height: 20)
            let offset = (grid.point(backCenter), grid.point(bench))
            backrest.position = CGPoint(x: offset.0.x - offset.1.x, y: offset.0.y - offset.1.y)
            node.addChild(backrest)
            place(node, at: bench)
        }
        place(
            PlaceholderArt.isoPrism(
                center: WaitingRoomLayout.vendingMachine, size: CGSize(width: 0.7, height: 0.5), height: 46,
                colors: Self.vending), at: WaitingRoomLayout.vendingMachine)
        place(
            PlaceholderArt.isoPrism(
                center: WaitingRoomLayout.waterCooler, size: CGSize(width: 0.32, height: 0.32), height: 30,
                colors: .steel), at: WaitingRoomLayout.waterCooler)
        place(
            PlaceholderArt.isoPrism(
                center: WaitingRoomLayout.magazineRack, size: CGSize(width: 0.25, height: 0.8), height: 22),
            at: WaitingRoomLayout.magazineRack)
        let counter = SKNode()
        counter.addChild(
            PlaceholderArt.isoPrism(
                center: WaitingRoomLayout.reception, size: CGSize(width: 0.6, height: 1.4), height: 24))
        let ticket = PlaceholderArt.label("受付", size: 7, color: PlaceholderArt.ink, bold: true)
        ticket.position = CGPoint(x: 0, y: 30)
        counter.addChild(ticket)
        place(counter, at: WaitingRoomLayout.reception)
        let plant = SKNode()
        plant.addChild(
            PlaceholderArt.isoPrism(
                center: WaitingRoomLayout.plant, size: CGSize(width: 0.35, height: 0.35), height: 12))
        let leaves = SKShapeNode(circleOfRadius: 11)
        leaves.fillColor = Self.leaf
        leaves.strokeColor = PlaceholderArt.outline
        leaves.position = CGPoint(x: 0, y: 22)
        plant.addChild(leaves)
        place(plant, at: WaitingRoomLayout.plant)
    }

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
