import AppKit
import KaishaCore
import SpriteKit

/// A salaryman: sprite frames from the `Characters` atlas (recolored per session by the
/// palette-swap shader), or a figure built from shapes when no atlas is bundled. Poses and
/// overlays follow PRD §9.5.
final class SalarymanNode: SKNode {
    let figure = SKNode()
    let body: SKShapeNode
    let head: SKShapeNode
    let arm: SKShapeNode
    let document: SKShapeNode
    let cup = SKShapeNode(rectOf: CGSize(width: 4, height: 4), cornerRadius: 1)
    let sprite = SKSpriteNode()
    private let shirt: SKShapeNode
    private let tie: SKShapeNode
    private let nameLabel: SKLabelNode
    private let nameTag: SKShapeNode
    private var bubble: BubbleNode?
    private var bubbleKind: BubbleNode.Kind?
    private var reduceMotion = false
    private(set) var activityCode = ""
    private(set) var target: CGPoint?
    private(set) var facing: ScreenFacing = .southWest
    private(set) var overlay: OverlayPlacement = .aboveRight

    /// Plates and bubbles above the head sit higher over a 32×48 sprite than over the shape figure.
    let headroom: CGFloat = SpriteLibrary.shared.hasArt ? 10 : 0

    /// Plates and bubbles draw above every desk, prop and character, so no text hides behind them.
    static let overlayZ: CGFloat = 1_000

    init(project: String, session: String, name: String) {
        body = SKShapeNode(rectOf: CGSize(width: 12, height: 14), cornerRadius: 2)
        head = SKShapeNode(circleOfRadius: 5.5)
        arm = SKShapeNode(rectOf: CGSize(width: 3, height: 10), cornerRadius: 1)
        document = SKShapeNode(rectOf: CGSize(width: 8, height: 10))
        shirt = SKShapeNode(rectOf: CGSize(width: 4, height: 5))
        tie = SKShapeNode(rectOf: CGSize(width: 2, height: 8))
        // Empty first: `setName` sizes the plate only when the text changes.
        nameLabel = PlaceholderArt.label("", size: 6, color: .white, bold: true)
        nameTag = SKShapeNode()
        super.init()
        setName(name)

        let shadow = SKShapeNode(ellipseOf: CGSize(width: 16, height: 6))
        shadow.fillColor = NSColor.black.withAlphaComponent(0.25)
        shadow.strokeColor = .clear
        addChild(shadow)

        body.fillColor = PlaceholderArt.suit
        body.strokeColor = PlaceholderArt.outline
        body.position = CGPoint(x: 0, y: 10)
        shirt.fillColor = PlaceholderArt.shirt
        shirt.strokeColor = .clear
        shirt.position = CGPoint(x: 0, y: 4)
        tie.fillColor = PaletteSwapShader.tieColor(project: project)
        tie.strokeColor = .clear
        tie.position = CGPoint(x: 0, y: 1)
        body.addChild(shirt)
        body.addChild(tie)

        head.fillColor = PlaceholderArt.skin
        head.strokeColor = PlaceholderArt.outline
        head.position = CGPoint(x: 0, y: 23)
        let hair = SKShapeNode(rectOf: CGSize(width: 11, height: 4), cornerRadius: 2)
        hair.fillColor = PlaceholderArt.hair
        hair.strokeColor = .clear
        hair.position = CGPoint(x: 0, y: 4)
        head.addChild(hair)

        arm.fillColor = PlaceholderArt.suit
        arm.strokeColor = PlaceholderArt.outline
        arm.position = CGPoint(x: 8, y: 22)
        arm.isHidden = true

        document.fillColor = .white
        document.strokeColor = PlaceholderArt.outline
        document.position = CGPoint(x: 7, y: 13)
        document.isHidden = true

        cup.fillColor = .white
        cup.strokeColor = PlaceholderArt.outline
        cup.position = CGPoint(x: 7, y: 14)
        cup.isHidden = true

        figure.addChild(body)
        figure.addChild(head)
        figure.addChild(arm)
        figure.addChild(document)
        figure.addChild(cup)
        addChild(figure)
        sprite.anchorPoint = CGPoint(x: 0.5, y: 4.0 / 48.0)  // art spec: feet anchor at (16, 4)
        sprite.isHidden = true
        PaletteSwapShader.apply(to: sprite, project: project, session: session)
        addChild(sprite)

        addNameTag()
    }

    private func addNameTag() {
        nameTag.fillColor = NSColor.black.withAlphaComponent(0.55)
        nameTag.strokeColor = .clear
        nameTag.position = lifted(overlay.plate)
        nameTag.zPosition = Self.overlayZ
        nameTag.addChild(nameLabel)
        addChild(nameTag)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// The name plate (session name, max 14 characters; FR-18).
    func setName(_ name: String) {
        guard nameLabel.text != name else { return }
        nameLabel.text = name
        let width = max(20, nameLabel.frame.width + 6)
        nameTag.path = CGPath(
            roundedRect: CGRect(x: -width / 2, y: -5, width: width, height: 10), cornerWidth: 3, cornerHeight: 3,
            transform: nil)
    }

    /// Which way the character faces: back view for the front row of an island, mirrored for
    /// the turned island along the left wall and the requesters at the bucho's desk.
    func setFacing(_ facing: ScreenFacing) {
        guard facing != self.facing else { return }
        self.facing = facing
        head.fillColor = facing.isAway ? PlaceholderArt.hair : PlaceholderArt.skin
        shirt.isHidden = facing.isAway
        tie.isHidden = facing.isAway
        figure.xScale = facing.isMirrored ? -1 : 1
        sprite.xScale = facing.isMirrored ? -1 : 1
    }

    /// Where the plate and bubble go for the spot the character is at (or walking to).
    func setOverlay(_ placement: OverlayPlacement) {
        guard placement != overlay else { return }
        overlay = placement
        nameTag.position = lifted(placement.plate)
        setBubble(bubbleKind, reduceMotion: reduceMotion)
    }

    /// Applies an activity: the catalog clip's pose, overlay and motion (PRD §9.5). `atDesk` keeps
    /// a session whose place is full seated at its desk (`AnimationCatalog.seatedClip`).
    func apply(_ activity: Activity, reduceMotion: Bool, atDesk: Bool = false) {
        let key = activity.visualKey + (atDesk ? "@desk" : "")
        guard key != activityCode else { return }
        activityCode = key
        let clip = atDesk ? AnimationCatalog.seatedClip(for: activity) : AnimationCatalog.clip(for: activity)
        figure.removeAllActions()
        figure.zRotation = 0
        figure.position = .zero
        head.zRotation = 0
        arm.isHidden = true
        arm.zRotation = 0
        document.isHidden = true
        cup.isHidden = true
        setBubble(clip.overlay.map(BubbleNode.Kind.init(overlay:)), reduceMotion: reduceMotion)

        if let frames = SpriteLibrary.shared.frames(for: clip) {
            playSprite(frames, clip: clip, reduceMotion: reduceMotion)
            return
        }
        sprite.isHidden = true
        figure.isHidden = false
        placeholderPose(clip.name, reduceMotion: reduceMotion)
    }

    /// Walks (or jumps, with Reduce Motion) to `point`, then runs `completion`.
    func move(to point: CGPoint, reduceMotion: Bool, completion: (() -> Void)? = nil) {
        guard target != point else {
            if action(forKey: "walk") == nil { completion?() }
            return
        }
        target = point
        removeAction(forKey: "walk")
        let distance = hypot(point.x - position.x, point.y - position.y)
        if reduceMotion || distance < 1 {
            position = point
            zPosition = IsoGrid.depth(point) + 0.5
            completion?()
            return
        }
        let walk = SKAction.customAction(withDuration: distance / 45) { node, elapsed in
            _ = elapsed
            node.zPosition = IsoGrid.depth(node.position) + 0.5
        }
        let move = SKAction.move(to: point, duration: distance / 45)
        move.timingMode = .easeInEaseOut
        let finish = SKAction.run { [weak self] in
            guard let self else { return }
            self.zPosition = IsoGrid.depth(point) + 0.5
            completion?()
        }
        run(.sequence([.group([move, walk]), finish]), withKey: "walk")
    }

    func place(at point: CGPoint) {
        removeAction(forKey: "walk")
        target = point
        position = point
        zPosition = IsoGrid.depth(point) + 0.5
    }

    func loop(bobHeight: CGFloat, period: TimeInterval, reduceMotion: Bool) {
        guard !reduceMotion else { return }
        figure.run(
            .repeatForever(
                .sequence([
                    .moveBy(x: 0, y: bobHeight, duration: period / 2),
                    .moveBy(x: 0, y: -bobHeight, duration: period / 2),
                ])))
    }

    private func setBubble(_ kind: BubbleNode.Kind?, reduceMotion: Bool) {
        bubble?.removeFromParent()
        bubble = nil
        bubbleKind = kind
        self.reduceMotion = reduceMotion
        guard let kind else { return }
        let node = BubbleNode(
            kind: kind, pointingAt: -overlay.bubble.x, fromBelow: overlay.isBelow, reduceMotion: reduceMotion)
        node.position = lifted(overlay.bubble)
        node.zPosition = Self.overlayZ + 10
        addChild(node)
        bubble = node
    }

    /// Overlays above the head clear the taller sprite art too.
    private func lifted(_ point: CGPoint) -> CGPoint {
        CGPoint(x: point.x, y: point.y > 0 ? point.y + headroom : point.y)
    }

    // MARK: Frames (OfficeOverlapTests)

    /// The name plate as painted, in this node's coordinates.
    var plateFrame: CGRect {
        Self.painted(nameTag).union(nameLabel.frame.offsetBy(dx: nameTag.position.x, dy: nameTag.position.y))
    }

    /// The bubble's box and tail as painted, raised by its bob, in this node's coordinates.
    var bubbleFrames: [CGRect] {
        guard let bubble else { return [] }
        return bubble.children.compactMap { child -> CGRect? in
            guard let shape = child as? SKShapeNode, child.name == "box" || child.name == "tail" else { return nil }
            var frame = Self.painted(shape).offsetBy(dx: bubble.position.x, dy: bubble.position.y)
            frame.size.height += BubbleNode.bob
            return frame
        }
    }

    /// A shape's path plus half its stroke, in its parent's coordinates. (`frame` adds about
    /// 1.2 pt of antialiasing margin on every side that never gets painted.)
    static func painted(_ shape: SKShapeNode) -> CGRect {
        guard let path = shape.path else { return CGRect(origin: shape.position, size: .zero) }
        let stroke = shape.strokeColor.alphaComponent > 0 ? shape.lineWidth / 2 : 0
        return path.boundingBoxOfPath.insetBy(dx: -stroke, dy: -stroke)
            .offsetBy(dx: shape.position.x, dy: shape.position.y)
    }
}
