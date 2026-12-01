import CoreGraphics
import KaishaCore

/// 2:1 dimetric grid: 64×32 floor tiles (art spec). `point(c, r)` maps grid coordinates
/// (c grows down-right, r grows down-left) to scene points; (0, 0) is the back corner.
struct IsoGrid {
    static let tileWidth: CGFloat = 64
    static let tileHeight: CGFloat = 32

    let origin: CGPoint
    let columns: Int
    let rows: Int

    func point(_ column: CGFloat, _ row: CGFloat) -> CGPoint {
        CGPoint(
            x: origin.x + (column - row) * Self.tileWidth / 2,
            y: origin.y - (column + row) * Self.tileHeight / 2)
    }

    func point(_ grid: CGPoint) -> CGPoint { point(grid.x, grid.y) }

    /// Diamond for tile (column, row), in scene coordinates.
    func tilePath(column: Int, row: Int) -> CGPath {
        let c = CGFloat(column)
        let r = CGFloat(row)
        let path = CGMutablePath()
        path.move(to: point(c, r))
        path.addLine(to: point(c + 1, r))
        path.addLine(to: point(c + 1, r + 1))
        path.addLine(to: point(c, r + 1))
        path.closeSubpath()
        return path
    }

    /// Things lower on screen are in front.
    static func depth(_ point: CGPoint) -> CGFloat { 1_000 - point.y }
}

/// Which way a character faces on screen. The art has south-west (front) and north-east (back)
/// strips; south-east and north-west mirror them (art guide §3.5).
enum ScreenFacing: Equatable, Sendable {
    case southWest, southEast, northEast, northWest

    /// Back to the viewer.
    var isAway: Bool { self == .northEast || self == .northWest }
    /// Drawn flipped horizontally.
    var isMirrored: Bool { self == .southEast || self == .northWest }
}

/// Where a character's name plate and bubble sit, relative to its feet (scene points, centers).
///
/// Neighbours in a desk row stand one tile apart: 32 pt across and 16 pt up the screen, closer
/// than a 14-character plate is wide. So plates and bubbles above the head lean away from the
/// neighbour standing up-left (or up-right) of it, and characters with their back to you carry
/// theirs on the floor in front of them. `OfficeOverlapTests` proves none of them ever covers
/// another character, plate or bubble.
struct OverlayPlacement: Equatable, Sendable {
    /// Center of the name plate.
    var plate: CGPoint
    /// Center of the bubble's box (its tail points at the character).
    var bubble: CGPoint

    /// Below the feet, on the floor: the bubble's tail points up.
    var isBelow: Bool { bubble.y < 0 }

    /// Plate just above the head, bubble above the plate. Sprite art adds `SalarymanNode` headroom.
    static func above(plate: CGFloat, bubble: CGFloat) -> Self {
        Self(plate: CGPoint(x: plate, y: 37), bubble: CGPoint(x: bubble, y: 54))
    }

    /// Plate on the floor just below the feet, bubble below the plate.
    static func below(plate: CGFloat, bubble: CGFloat) -> Self {
        Self(plate: CGPoint(x: plate, y: -7), bubble: CGPoint(x: bubble, y: -25.5))
    }

    /// Back row of a desk row running down-right: the 59-pt plate clears the neighbour up-left,
    /// the bubble clears both neighbours' plates.
    static let aboveRight = above(plate: 12, bubble: 31)
    /// Mirror image, for rows running down-left.
    static let aboveLeft = above(plate: -12, bubble: -31)
    static let belowLeft = below(plate: -12, bubble: -31)
    static let belowRight = below(plate: 12, bubble: 31)
}

/// One employee desk: where the desk stands, where its occupant sits, and which way they face.
struct DeskSlot {
    /// Desk center in grid coordinates (x = column, y = row).
    let desk: CGPoint
    /// Desk footprint in tiles (columns × rows): desks along the left wall are turned.
    let deskSize: CGSize
    /// Seat in grid coordinates.
    let seat: CGPoint
    let facing: ScreenFacing
    let overlay: OverlayPlacement

    /// Where the seat joins the aisles: behind the back row, in front of the front row.
    let aisle: CGPoint

    /// Seated with their back to the viewer (front row of an island).
    var facingAway: Bool { facing.isAway }
    var spot: FloorSpot { FloorSpot(point: seat, aisle: aisle, facing: facing, overlay: overlay) }
}

/// Where a session stands away from its desk (PRD §9.5), which way it faces and where its
/// plate and bubble go there.
struct StandSpot: Equatable {
    /// Grid coordinates.
    let point: CGPoint
    let facing: ScreenFacing
    let overlay: OverlayPlacement
    /// Where the spot joins the aisles.
    let aisle: CGPoint

    var spot: FloorSpot { FloorSpot(point: point, aisle: aisle, facing: facing, overlay: overlay) }
}

/// Anywhere a character rests on the floor (a seat, a stand spot, the elevator doorway), with the
/// aisle point it walks in and out by.
struct FloorSpot: Equatable {
    let point: CGPoint
    let aisle: CGPoint
    let facing: ScreenFacing
    let overlay: OverlayPlacement
    /// The elevator doorway on the way out: the character fades out there.
    var vanishes = false
}

/// A piece of furniture: footprint center (grid) and size (columns × rows, tiles).
struct Footprint: Equatable {
    let center: CGPoint
    let size: CGSize
}

/// Fixed placement of everything in the 480×320 office canvas.
///
/// Traditional Japanese layout: two desk islands (島, shima) of three back-to-back pairs. The
/// window island runs along the window wall, the wall island along the left wall, so every back
/// row's plates sit on a wall and the islands never stack up on screen. Props and the elevator
/// fill the back corner between them; the bucho's desk faces the room from the front corner.
enum OfficeLayout {
    static let canvas = CGSize(width: 480, height: 320)
    static let wallHeight: CGFloat = 96
    static let grid = IsoGrid(origin: CGPoint(x: 208, y: 204), columns: 7, rows: 5)

    /// Desk footprint along its island × across it, in tiles.
    static let deskLength: CGFloat = 0.95
    static let deskDepth: CGFloat = 0.5

    /// The bucho's (your) desk in the front corner, long side facing the room.
    static let buchoDesk = CGPoint(x: 5.75, y: 4.3)
    static let buchoDeskSize = CGSize(width: 0.7, height: 1.3)
    /// "YOU" sits beside the desk: below it is the bottom edge of the canvas.
    static let youLabelOffset = CGPoint(x: 24, y: 0)

    /// Window island: columns 4.4…6.4, back row under the windows. Wall island: rows 2.5…4.5.
    static let windowIslandColumns: [CGFloat] = [4.4, 5.4, 6.4]
    static let wallIslandRows: [CGFloat] = [2.5, 3.5, 4.5]

    /// 12 desks, ordered nearest-to-bucho first (desk 0).
    static let slots: [DeskSlot] = {
        var all: [DeskSlot] = []
        let along = CGSize(width: deskLength, height: deskDepth)
        let turned = CGSize(width: deskDepth, height: deskLength)
        for column in windowIslandColumns {
            all.append(
                DeskSlot(
                    desk: CGPoint(x: column, y: 0.95), deskSize: along, seat: CGPoint(x: column, y: 0.45),
                    facing: .southWest, overlay: .aboveRight, aisle: CGPoint(x: column, y: 0.13)))
            all.append(
                DeskSlot(
                    desk: CGPoint(x: column, y: 1.45), deskSize: along, seat: CGPoint(x: column, y: 1.95),
                    facing: .northEast, overlay: .belowLeft, aisle: CGPoint(x: column, y: 2.3)))
        }
        for row in wallIslandRows {
            all.append(
                DeskSlot(
                    desk: CGPoint(x: 0.95, y: row), deskSize: turned, seat: CGPoint(x: 0.45, y: row),
                    facing: .southEast, overlay: .aboveLeft, aisle: CGPoint(x: 0.13, y: row)))
            all.append(
                DeskSlot(
                    desk: CGPoint(x: 1.45, y: row), deskSize: turned, seat: CGPoint(x: 1.95, y: row),
                    facing: .northWest, overlay: .belowRight, aisle: CGPoint(x: 2.3, y: row)))
        }
        return all.sorted { distanceToBucho($0.desk) < distanceToBucho($1.desk) }
    }()

    /// Window centers on the back-right wall (grid row 0), matching the office's three panes.
    static let windowCenters: [CGPoint] = [CGPoint(x: 1.5, y: 0), CGPoint(x: 3.5, y: 0), CGPoint(x: 5.5, y: 0)]

    /// Desk indices nearest a window first (by seat). The first half is the window zone where
    /// active sessions sit; quiet sessions move to the rest (FR-33).
    static let desksByWindowDistance: [Int] = slots.indices.sorted { lhs, rhs in
        (distanceToWindow(slots[lhs].seat), lhs) < (distanceToWindow(slots[rhs].seat), rhs)
    }

    static func seat(forDesk index: Int) -> CGPoint { grid.point(slots[index].seat) }
    static func deskPoint(_ index: Int) -> CGPoint { grid.point(slots[index].desk) }

    // Props along the window wall and the left wall, in the back corner between the islands.
    static let filingCabinet = Footprint(center: CGPoint(x: 1.4, y: 0.305), size: CGSize(width: 0.55, height: 0.45))
    static let copier = Footprint(center: CGPoint(x: 2.4, y: 0.355), size: CGSize(width: 0.7, height: 0.55))
    static let shredder = Footprint(center: CGPoint(x: 3.4, y: 0.255), size: CGSize(width: 0.4, height: 0.35))
    /// Under the wall clock (left wall, row 1.25).
    static let timeClock = Footprint(center: CGPoint(x: 0.205, y: 1.25), size: CGSize(width: 0.25, height: 0.45))
    static let wallClockRow: CGFloat = 1.25

    /// Elevator on the left wall in the back corner: where sessions arrive and leave.
    static let elevator = CGPoint(x: 0.4, y: 0.45)
    /// Rows the elevator door spans on the left wall.
    static let elevatorDoor: ClosedRange<CGFloat> = 0.05...0.95

    /// Office signs along the bottom edge (break room, waiting room).
    static let overflowSign = CGPoint(x: 70, y: 14)
    static let waitingSign = CGPoint(x: canvas.width - 70, y: 14)

    /// Where sessions stand for an activity that leaves the desk (PRD §9.5), first come first
    /// served: one spot per prop and one at the bucho's desk (the strip in front of it is too
    /// shallow for a second requester's plate and bubble). Sessions beyond a place's spots wait at
    /// their desk instead of stacking on a spot. The elevator is a doorway everyone passes.
    static func standSpots(_ place: AnimationClip.Place) -> [StandSpot] {
        switch place {
        case .desk: []
        case .bucho:
            // The requester faces the desk (SE, the hanko-request strip mirrored).
            [
                StandSpot(
                    point: CGPoint(x: 5.1, y: 4.8), facing: .southEast, overlay: .below(plate: -12, bubble: -12),
                    aisle: CGPoint(x: 4.6, y: 4.35))
            ]
        case .copier:
            [
                StandSpot(
                    point: CGPoint(x: 2.4, y: 0.95), facing: .northEast, overlay: .above(plate: 12, bubble: 12),
                    aisle: CGPoint(x: 2.4, y: 1.4))
            ]
        case .filing:
            // Leans further right: the elevator doorway is up-left of it.
            [
                StandSpot(
                    point: CGPoint(x: 1.4, y: 0.95), facing: .northEast, overlay: .above(plate: 28, bubble: 28),
                    aisle: CGPoint(x: 1.4, y: 1.4))
            ]
        case .shredder:
            [
                StandSpot(
                    point: CGPoint(x: 3.3, y: 0.75), facing: .northEast, overlay: .above(plate: 12, bubble: 12),
                    aisle: CGPoint(x: 3.3, y: 1.4))
            ]
        case .timeClock:
            [
                StandSpot(
                    point: CGPoint(x: 0.55, y: 1.25), facing: .northWest, overlay: .aboveLeft,
                    aisle: CGPoint(x: 0.95, y: 1.4))
            ]
        case .elevator:
            [StandSpot(point: elevator, facing: .northWest, overlay: .aboveLeft, aisle: CGPoint(x: 0.9, y: 0.75))]
        }
    }

    /// The spot for the `index`-th session at `place`, or nil when the place is full (or is the desk).
    static func standSpot(_ place: AnimationClip.Place, index: Int) -> StandSpot? {
        let spots = standSpots(place)
        if place == .elevator { return spots.first }
        return spots.indices.contains(index) ? spots[index] : nil
    }

    /// The elevator doorway on the way out (leavers fade out there).
    static var doorwayOut: FloorSpot {
        var spot = standSpots(.elevator)[0].spot
        spot.vanishes = true
        return spot
    }

    /// Aisles: links between waypoints (grid) that walks follow, so nobody walks through a desk, a
    /// prop or anyone at a spot. Every link keeps `Aisles.spotClearance` from every seat and stand
    /// spot and `Aisles.furnitureClearance` from furniture (`OfficeWalkTests`); each spot joins them
    /// at its `aisle` point.
    static let aisleLinks: [(CGPoint, CGPoint)] = {
        func p(_ c: CGFloat, _ r: CGFloat) -> CGPoint { CGPoint(x: c, y: r) }
        var links: [(CGPoint, CGPoint)] = [
            // Back corner: from the elevator to the corridor in front of the props.
            (p(0.9, 0.75), p(0.95, 1.4)), (p(0.95, 1.4), p(1.4, 1.4)), (p(1.4, 1.4), p(2.4, 1.4)),
            (p(2.4, 1.4), p(3.3, 1.4)), (p(3.3, 1.4), p(3.7, 1.4)),
            // Down the left wall, behind the wall island's back row.
            (p(0.95, 1.4), p(0.5, 1.85)), (p(0.5, 1.85), p(0.13, 2.15)), (p(0.13, 2.15), p(0.13, 2.5)),
            // Between the shredder and the window island, then along the window wall behind its back row.
            (p(3.7, 1.4), p(3.7, 0.75)), (p(3.7, 0.75), p(3.85, 0.45)), (p(3.85, 0.45), p(3.95, 0.13)),
            (p(3.95, 0.13), p(4.4, 0.13)),
            // In front of the window island's front row.
            (p(3.7, 1.4), p(3.7, 1.95)), (p(3.7, 1.95), p(4.0, 2.3)), (p(4.0, 2.3), p(4.4, 2.3)),
            // In front of the wall island's front row.
            (p(2.4, 1.4), p(2.3, 2.5)),
            // Across the middle to the bucho's desk, clear of the 部長 plate on it.
            (p(4.0, 2.3), p(4.3, 3.3)), (p(2.3, 3.5), p(4.3, 3.3)), (p(4.3, 3.3), p(4.6, 4.35)),
            (p(2.3, 4.5), p(4.6, 4.35)),
        ]
        for (first, second) in zip(wallIslandRows, wallIslandRows.dropFirst()) {
            links.append((p(0.13, first), p(0.13, second)))
            links.append((p(2.3, first), p(2.3, second)))
        }
        for (first, second) in zip(windowIslandColumns, windowIslandColumns.dropFirst()) {
            links.append((p(first, 0.13), p(second, 0.13)))
            links.append((p(first, 2.3), p(second, 2.3)))
        }
        return links
    }()

    /// Everything a character must not stand inside, with names for test messages.
    static var furniture: [(name: String, footprint: Footprint)] {
        var all: [(String, Footprint)] = slots.enumerated().map {
            ("desk \($0.offset)", Footprint(center: $0.element.desk, size: $0.element.deskSize))
        }
        all.append(("bucho's desk", Footprint(center: buchoDesk, size: buchoDeskSize)))
        all.append(("filing cabinet", filingCabinet))
        all.append(("copier", copier))
        all.append(("shredder", shredder))
        all.append(("time clock", timeClock))
        return all
    }

    private static func distanceToWindow(_ point: CGPoint) -> CGFloat {
        windowCenters.map { hypot(point.x - $0.x, point.y - $0.y) }.min() ?? .infinity
    }

    private static func distanceToBucho(_ point: CGPoint) -> CGFloat {
        hypot(point.x - buchoDesk.x, point.y - buchoDesk.y)
    }
}
