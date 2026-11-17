import AppKit
import SpriteKit

/// Programmatic placeholder art (PRD FR-20). Final sprites replace these via the
/// AnimationCatalog in Phase 1.1 without changing scene logic.
@MainActor
enum PlaceholderArt {
    static let carpetA = NSColor(hex: 0x8E9AAF)
    static let carpetB = NSColor(hex: 0x848FA4)
    static let leftWall = NSColor(hex: 0xD9CDB4)
    static let rightWall = NSColor(hex: 0xE8DDC6)
    static let window = NSColor(hex: 0x9CC9E8)
    static let windowFrame = NSColor(hex: 0x6D6255)
    static let elevator = NSColor(hex: 0xA7A9AC)
    static let woodTop = NSColor(hex: 0xC89B6D)
    static let woodLeft = NSColor(hex: 0xA87D52)
    static let woodRight = NSColor(hex: 0x8F6842)
    static let suit = NSColor(hex: 0x2E3A59)
    static let shirt = NSColor(hex: 0xF5F1E8)
    static let skin = NSColor(hex: 0xF1C7A0)
    static let hair = NSColor(hex: 0x2B2622)
    static let outline = NSColor(hex: 0x2B2622)
    static let screenOff = NSColor(hex: 0x3A3F4B)
    static let screenGlow = NSColor(hex: 0x5FD0E0)
    static let hankoRed = NSColor(hex: 0xC8372D)
    static let amber = NSColor(hex: 0xE0A030)
    static let doneGreen = NSColor(hex: 0x4CAF6A)
    static let ink = NSColor(hex: 0x2B2622)

    /// Tie colors assigned per project so sessions in the same repo match.
    static let ties: [NSColor] = [0xC8372D, 0x2F8F6F, 0xE0A030, 0x5B6CC4, 0xB04A8C, 0x3FA7B5, 0x8C6D3F, 0xD9644A]
        .map { NSColor(hex: $0) }

    static func tieColor(for project: String) -> NSColor {
        var hash: UInt64 = 1_469_598_103_934_665_603  // FNV-1a, stable across launches
        for byte in project.utf8 {
            hash ^= UInt64(byte)
            hash = hash &* 1_099_511_628_211
        }
        return ties[Int(hash % UInt64(ties.count))]
    }

    static func polygon(_ points: [CGPoint], fill: NSColor, stroke: NSColor? = nil) -> SKShapeNode {
        let path = CGMutablePath()
        path.addLines(between: points)
        path.closeSubpath()
        let node = SKShapeNode(path: path)
        node.fillColor = fill
        node.strokeColor = stroke ?? .clear
        node.lineWidth = stroke == nil ? 0 : 1
        node.isAntialiased = false
        return node
    }

    struct PrismColors {
        let top: NSColor
        let left: NSColor
        let right: NSColor

        @MainActor static let wood = PrismColors(top: woodTop, left: woodLeft, right: woodRight)
    }

    /// An isometric prism with a `size` (columns × rows, in tiles) footprint centered on grid point
    /// `center`, raised `height` points. Drawn relative to the center's scene position.
    static func isoPrism(center: CGPoint, size: CGSize, height: CGFloat, colors: PrismColors = .wood) -> SKNode {
        let grid = OfficeLayout.grid
        let origin = grid.point(center)
        func corner(_ dc: CGFloat, _ dr: CGFloat) -> CGPoint {
            let p = grid.point(center.x + dc * size.width / 2, center.y + dr * size.height / 2)
            return CGPoint(x: p.x - origin.x, y: p.y - origin.y)
        }
        let footprint = Footprint(north: corner(-1, -1), east: corner(1, -1), south: corner(1, 1), west: corner(-1, 1))
        return faces(of: footprint, height: height, colors: colors)
    }

    /// The four floor corners of a prism, relative to its center.
    struct Footprint {
        let north: CGPoint
        let east: CGPoint
        let south: CGPoint
        let west: CGPoint
    }

    private static func faces(of footprint: Footprint, height: CGFloat, colors: PrismColors) -> SKNode {
        let (north, east, south, west) = (footprint.north, footprint.east, footprint.south, footprint.west)
        let lift = CGPoint(x: 0, y: height)
        func add(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: a.x + b.x, y: a.y + b.y) }
        let node = SKNode()
        node.addChild(polygon([west, south, add(south, lift), add(west, lift)], fill: colors.left))
        node.addChild(polygon([south, east, add(east, lift), add(south, lift)], fill: colors.right))
        node.addChild(
            polygon(
                [add(north, lift), add(east, lift), add(south, lift), add(west, lift)], fill: colors.top,
                stroke: outline))
        return node
    }

    static func label(_ text: String, size: CGFloat, color: NSColor, bold: Bool = false) -> SKLabelNode {
        let node = SKLabelNode(fontNamed: bold ? "Menlo-Bold" : "Menlo")
        node.text = text
        node.fontSize = size
        node.fontColor = color
        node.verticalAlignmentMode = .center
        node.horizontalAlignmentMode = .center
        return node
    }
}
