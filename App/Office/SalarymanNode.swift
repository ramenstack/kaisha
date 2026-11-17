import AppKit
import KaishaCore
import SpriteKit

/// Placeholder salaryman built from shapes. Poses and overlays follow PRD §9.5;
/// real sprite frames replace the shapes in Phase 1.1.
final class SalarymanNode: SKNode {
    private let figure = SKNode()
    private let body: SKShapeNode
    private let head: SKShapeNode
    private let arm: SKShapeNode
    private let document: SKShapeNode
    private let shirt: SKShapeNode
    private let tie: SKShapeNode
    private let nameLabel: SKLabelNode
    private let nameTag: SKShapeNode
    private var bubble: BubbleNode?
    private(set) var activityCode = ""
    private(set) var target: CGPoint?
    private var facingAway = false

    init(project: String, name: String) {
        body = SKShapeNode(rectOf: CGSize(width: 12, height: 14), cornerRadius: 2)
        head = SKShapeNode(circleOfRadius: 5.5)
        arm = SKShapeNode(rectOf: CGSize(width: 3, height: 10), cornerRadius: 1)
        document = SKShapeNode(rectOf: CGSize(width: 8, height: 10))
        shirt = SKShapeNode(rectOf: CGSize(width: 4, height: 5))
        tie = SKShapeNode(rectOf: CGSize(width: 2, height: 8))
        nameLabel = PlaceholderArt.label(name, size: 6, color: .white, bold: true)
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
        tie.fillColor = PlaceholderArt.tieColor(for: project)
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

        figure.addChild(body)
        figure.addChild(head)
        figure.addChild(arm)
        figure.addChild(document)
        addChild(figure)

        nameTag.fillColor = NSColor.black.withAlphaComponent(0.55)
        nameTag.strokeColor = .clear
        nameTag.position = CGPoint(x: 0, y: 37)
        nameTag.zPosition = 400  // keep tags readable above desks in front
        nameTag.addChild(nameLabel)
        addChild(nameTag)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }

    /// Name tag above the head (session name, max 14 characters).
    func setName(_ name: String) {
        guard nameLabel.text != name else { return }
        nameLabel.text = name
        let width = max(20, nameLabel.frame.width + 6)
        nameTag.path = CGPath(
            roundedRect: CGRect(x: -width / 2, y: -5, width: width, height: 10), cornerWidth: 3, cornerHeight: 3,
            transform: nil)
    }

    /// Back view (front row of an island, facing the desk away from the viewer).
    func setFacingAway(_ away: Bool) {
        guard away != facingAway else { return }
        facingAway = away
        head.fillColor = away ? PlaceholderArt.hair : PlaceholderArt.skin
        shirt.isHidden = away
        tie.isHidden = away
    }

    /// Applies an activity: pose, overlay and idle motion.
    func apply(_ activity: Activity, reduceMotion: Bool) {
        guard activity.visualKey != activityCode else { return }
        activityCode = activity.visualKey
        figure.removeAllActions()
        figure.zRotation = 0
        figure.position = .zero
        head.zRotation = 0
        arm.isHidden = true
        document.isHidden = true
        setBubble(nil)

        switch activity {
        case .needsPermission:
            document.isHidden = false
            setBubble(.alert)
        case .needsAnswer:
            arm.isHidden = false
            setBubble(.question)
        case .thinking:
            setBubble(.thinking)
            loop(bobHeight: 1, period: 1.2, reduceMotion: reduceMotion)
        case .coding, .running, .reading, .delegating, .compacting:
            loop(bobHeight: 1, period: 0.3, reduceMotion: reduceMotion)
        case .napping:
            setBubble(.sleeping)
            if !reduceMotion {
                head.run(
                    .repeatForever(
                        .sequence([.rotate(toAngle: -0.25, duration: 1.2), .rotate(toAngle: 0, duration: 1.2)])))
            }
        case .done:
            if !reduceMotion {
                figure.run(
                    .sequence([
                        .rotate(toAngle: -0.35, duration: 0.25), .wait(forDuration: 0.4),
                        .rotate(toAngle: 0, duration: 0.25),
                    ]))
            }
        case .error:
            setBubble(.error)
        case .waitingOnPR(let pr):
            setBubble(.pullRequest(pr.ci, needsAttention: pr.needsAttention))
        case .rateLimited:
            setBubble(.clock)
        case .unknown:
            setBubble(.unknown)
        case .idle, .arriving, .leaving:
            loop(bobHeight: 0.5, period: 2.4, reduceMotion: reduceMotion)
        }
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

    private func loop(bobHeight: CGFloat, period: TimeInterval, reduceMotion: Bool) {
        guard !reduceMotion else { return }
        figure.run(
            .repeatForever(
                .sequence([
                    .moveBy(x: 0, y: bobHeight, duration: period / 2),
                    .moveBy(x: 0, y: -bobHeight, duration: period / 2),
                ])))
    }

    private func setBubble(_ kind: BubbleNode.Kind?) {
        bubble?.removeFromParent()
        bubble = nil
        guard let kind else { return }
        let node = BubbleNode(kind: kind)
        node.position = CGPoint(x: 0, y: 51)
        node.zPosition = 10
        addChild(node)
        bubble = node
    }
}
