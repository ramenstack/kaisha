import AppKit
import KaishaCore
import SpriteKit

/// Placeholder office props that sessions walk to (PRD §9.5): the copier (running), filing
/// cabinet (reading), shredder (compacting) and time clock (rate limited). A prop "runs" while
/// someone is using it — the copier's scan light sweeps, the shredder drops strips.
final class PropNode: SKNode {
    enum Kind {
        case copier, filingCabinet, shredder, timeClock
    }

    let kind: Kind
    private let activityLight = SKShapeNode(rectOf: CGSize(width: 6, height: 2))
    private var running = false

    init(kind: Kind) {
        self.kind = kind
        super.init()
        let grid = OfficeLayout.grid
        let center: CGPoint
        switch kind {
        case .copier:
            center = OfficeLayout.copier
            addChild(
                PlaceholderArt.isoPrism(
                    center: center, size: CGSize(width: 0.7, height: 0.55), height: 26, colors: .steel))
            activityLight.position = CGPoint(x: 0, y: 30)
        case .filingCabinet:
            center = OfficeLayout.filingCabinet
            addChild(
                PlaceholderArt.isoPrism(
                    center: center, size: CGSize(width: 0.55, height: 0.45), height: 34, colors: .steel))
            for drawer in 0..<4 {
                let handle = SKShapeNode(rectOf: CGSize(width: 4, height: 1))
                handle.fillColor = PlaceholderArt.outline
                handle.strokeColor = .clear
                handle.position = CGPoint(x: -4, y: 6 + CGFloat(drawer) * 8)
                addChild(handle)
            }
        case .shredder:
            center = OfficeLayout.shredder
            addChild(
                PlaceholderArt.isoPrism(
                    center: center, size: CGSize(width: 0.4, height: 0.35), height: 16, colors: .charcoal))
            activityLight.position = CGPoint(x: 0, y: 19)
        case .timeClock:
            center = OfficeLayout.timeClock
            addChild(
                PlaceholderArt.isoPrism(
                    center: center, size: CGSize(width: 0.25, height: 0.45), height: 22, colors: .beige))
            let face = SKShapeNode(rectOf: CGSize(width: 6, height: 5))
            face.fillColor = .white
            face.strokeColor = PlaceholderArt.outline
            face.position = CGPoint(x: 2, y: 30)
            addChild(face)
        }
        position = grid.point(center)
        zPosition = IsoGrid.depth(position)
        activityLight.fillColor = PlaceholderArt.doneGreen
        activityLight.strokeColor = .clear
        activityLight.isHidden = true
        activityLight.zPosition = 1
        addChild(activityLight)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Animates the prop while at least one session uses it.
    func setRunning(_ isRunning: Bool, reduceMotion: Bool) {
        guard isRunning != running else { return }
        running = isRunning
        activityLight.removeAllActions()
        removeAction(forKey: "strips")
        activityLight.isHidden = !isRunning || (kind != .copier && kind != .shredder)
        guard isRunning, !reduceMotion else { return }
        switch kind {
        case .copier:
            activityLight.run(
                .repeatForever(
                    .sequence([.moveTo(x: -8, duration: 0), .moveTo(x: 8, duration: 0.6), .wait(forDuration: 0.2)])))
        case .shredder:
            let strip = SKAction.run { [weak self] in self?.dropStrip() }
            run(.repeatForever(.sequence([strip, .wait(forDuration: 0.25)])), withKey: "strips")
        case .filingCabinet, .timeClock:
            break
        }
    }

    private func dropStrip() {
        let strip = SKShapeNode(rectOf: CGSize(width: 1, height: 4))
        strip.fillColor = .white
        strip.strokeColor = .clear
        strip.position = CGPoint(x: CGFloat.random(in: -4...4), y: 14)
        strip.zPosition = 2
        addChild(strip)
        strip.run(
            .sequence([
                .group([.moveBy(x: 0, y: -10, duration: 0.5), .fadeOut(withDuration: 0.5)]), .removeFromParent(),
            ]))
    }
}

extension PlaceholderArt.PrismColors {
    @MainActor static let steel = PlaceholderArt.PrismColors(
        top: NSColor(hex: 0xC9CCD1), left: NSColor(hex: 0xA3A7AE), right: NSColor(hex: 0x8B9098))
    @MainActor static let charcoal = PlaceholderArt.PrismColors(
        top: NSColor(hex: 0x5A5F69), left: NSColor(hex: 0x444851), right: NSColor(hex: 0x363A42))
    @MainActor static let beige = PlaceholderArt.PrismColors(
        top: NSColor(hex: 0xE8DCC0), left: NSColor(hex: 0xCDBF9F), right: NSColor(hex: 0xB8AA8A))
}
