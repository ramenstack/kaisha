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

/// One employee desk: where the desk stands, where its occupant sits, and which way they face.
struct DeskSlot {
    /// Desk center in grid coordinates (x = column, y = row).
    let desk: CGPoint
    /// Seat in grid coordinates.
    let seat: CGPoint
    /// Seated with their back to the viewer (front row of an island).
    let facingAway: Bool
}

/// Fixed placement of everything in the 480×320 office canvas.
///
/// Traditional Japanese layout: two desk islands (島, shima) of six back-to-back desks,
/// with the bucho's desk at the head of the islands facing them.
enum OfficeLayout {
    static let canvas = CGSize(width: 480, height: 320)
    static let wallHeight: CGFloat = 96
    static let grid = IsoGrid(origin: CGPoint(x: 208, y: 204), columns: 7, rows: 5)

    /// Desk footprint in tiles (columns × rows).
    static let deskSize = CGSize(width: 0.95, height: 0.5)

    /// The bucho's (your) desk at the head of the islands, long side facing them.
    static let buchoDesk = CGPoint(x: 5.6, y: 2.45)
    static let buchoDeskSize = CGSize(width: 0.7, height: 1.3)

    /// 12 desks, ordered nearest-to-bucho first (desk 0).
    static let slots: [DeskSlot] = {
        var all: [DeskSlot] = []
        let islands = [
            IslandRows(backSeat: 0.45, backDesk: 0.95, frontDesk: 1.45, frontSeat: 1.95),
            IslandRows(backSeat: 2.95, backDesk: 3.45, frontDesk: 3.95, frontSeat: 4.45),
        ]
        for island in islands {
            for column in [1.0, 2.0, 3.0] as [CGFloat] {
                all.append(
                    DeskSlot(
                        desk: CGPoint(x: column, y: island.backDesk), seat: CGPoint(x: column, y: island.backSeat),
                        facingAway: false))
                all.append(
                    DeskSlot(
                        desk: CGPoint(x: column, y: island.frontDesk), seat: CGPoint(x: column, y: island.frontSeat),
                        facingAway: true))
            }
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

    /// Spots in front of the bucho's desk where requests queue up (needs permission).
    static func buchoQueueSpot(_ index: Int) -> CGPoint {
        let spots: [CGPoint] = [
            CGPoint(x: 4.75, y: 2.45), CGPoint(x: 4.75, y: 1.85), CGPoint(x: 4.75, y: 3.05), CGPoint(x: 4.25, y: 2.15),
        ]
        return grid.point(spots[index % spots.count])
    }

    /// Elevator doorway on the left wall, where sessions arrive and leave.
    static let elevator = CGPoint(x: 0.35, y: 4.3)

    // Props along the back-right wall and the left wall (grid coordinates of their centers).
    static let filingCabinet = CGPoint(x: 4.15, y: 0.35)
    static let copier = CGPoint(x: 5.05, y: 0.35)
    static let shredder = CGPoint(x: 6.35, y: 0.4)
    static let timeClock = CGPoint(x: 0.15, y: 1.6)

    /// Where a session stands for an activity that leaves the desk (PRD §9.5), staggered so a
    /// crowd doesn't stack on one tile. Desk activities use the seat instead.
    static func standSpot(_ place: AnimationClip.Place, index: Int) -> CGPoint? {
        let step = CGFloat(index % 3) * 0.32
        switch place {
        case .desk: return nil
        case .bucho: return buchoQueueSpot(index)
        case .copier: return grid.point(copier.x + step * 0.6, copier.y + 0.6 + step)
        case .filing: return grid.point(filingCabinet.x - step * 0.6, filingCabinet.y + 0.6 + step)
        case .shredder: return grid.point(shredder.x, shredder.y + 0.6 + step)
        case .timeClock: return grid.point(timeClock.x + 0.45 + step, timeClock.y + step * 0.5)
        case .elevator: return grid.point(elevator.x, elevator.y)
        }
    }

    /// Grid rows of one desk island: back-row seats, the two desk rows, front-row seats.
    private struct IslandRows {
        let backSeat: CGFloat
        let backDesk: CGFloat
        let frontDesk: CGFloat
        let frontSeat: CGFloat
    }

    private static func distanceToWindow(_ point: CGPoint) -> CGFloat {
        windowCenters.map { hypot(point.x - $0.x, point.y - $0.y) }.min() ?? .infinity
    }

    private static func distanceToBucho(_ point: CGPoint) -> CGFloat {
        hypot(point.x - buchoDesk.x, point.y - buchoDesk.y)
    }
}
