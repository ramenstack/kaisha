import AppKit
import KaishaCore
import SpriteKit

/// An employee desk in a desk island, with a monitor and a desk lamp that lights red when
/// its occupant needs you.
final class DeskNode: SKNode {
    private let screen: SKShapeNode
    private let lamp: SKShapeNode

    init(slot: DeskSlot) {
        let grid = OfficeLayout.grid
        let base = grid.point(slot.desk)
        screen = SKShapeNode(rectOf: CGSize(width: 11, height: 8))
        screen.fillColor = PlaceholderArt.screenOff
        screen.strokeColor = PlaceholderArt.outline
        screen.lineWidth = 1
        lamp = SKShapeNode(circleOfRadius: 2.5)
        lamp.fillColor = PlaceholderArt.hankoRed
        lamp.strokeColor = .clear
        lamp.isHidden = true
        super.init()
        position = base
        zPosition = IsoGrid.depth(base)

        addChild(PlaceholderArt.isoPrism(center: slot.desk, size: slot.deskSize, height: 12))
        // Monitor sits on the far edge of the desk from its occupant, the lamp at one end.
        let away = CGPoint(x: (slot.desk.x - slot.seat.x) * 0.24, y: (slot.desk.y - slot.seat.y) * 0.24)
        let monitorPoint = grid.point(slot.desk.x + away.x, slot.desk.y + away.y)
        screen.position = CGPoint(x: monitorPoint.x - base.x, y: monitorPoint.y - base.y + 18)
        let alongColumns = slot.deskSize.width >= slot.deskSize.height
        let lampPoint = grid.point(slot.desk.x - (alongColumns ? 0.35 : 0), slot.desk.y - (alongColumns ? 0 : 0.35))
        lamp.position = CGPoint(x: lampPoint.x - base.x, y: lampPoint.y - base.y + 15)
        addChild(screen)
        addChild(lamp)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Updates the desk for its occupant (or clears it).
    func update(occupant: SessionState?) {
        guard let occupant else {
            screen.fillColor = PlaceholderArt.screenOff
            lamp.isHidden = true
            return
        }
        lamp.isHidden = !occupant.activity.needsYou
        switch occupant.activity {
        case .thinking, .coding, .running, .reading, .delegating, .compacting:
            screen.fillColor = PlaceholderArt.screenGlow
        default:
            screen.fillColor = PlaceholderArt.screenOff
        }
    }
}

/// The bucho's (your) desk at the head of the islands: name plate, red hanko, "YOU" tag.
final class BuchoDeskNode: SKNode {
    override init() {
        super.init()
        let base = OfficeLayout.grid.point(OfficeLayout.buchoDesk)
        position = base
        zPosition = IsoGrid.depth(base)
        addChild(
            PlaceholderArt.isoPrism(center: OfficeLayout.buchoDesk, size: OfficeLayout.buchoDeskSize, height: 14))
        let hanko = SKShapeNode(circleOfRadius: 3)
        hanko.fillColor = PlaceholderArt.hankoRed
        hanko.strokeColor = .clear
        hanko.position = CGPoint(x: 9, y: 16)
        addChild(hanko)
        let plate = PlaceholderArt.label("部長", size: 8, color: PlaceholderArt.ink, bold: true)
        plate.position = CGPoint(x: -7, y: 16)
        addChild(plate)
        let you = PlaceholderArt.label("YOU", size: 7, color: PlaceholderArt.hankoRed, bold: true)
        you.position = OfficeLayout.youLabelOffset
        addChild(you)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
