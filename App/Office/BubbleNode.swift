import AppKit
import KaishaCore
import SpriteKit

/// Speech bubble overlay ("!", "?", "…", "Zzz") above a salaryman's head.
final class BubbleNode: SKNode {
    enum Kind: Equatable {
        case alert  // needs permission
        case question  // needs answer
        case thinking
        case sleeping
        case error
        /// Ringi-sho in the tray: CI badge per FR-12.
        case pullRequest(PRStatus.CI, needsAttention: Bool)
        case clock
        case helpers(Int)
        case unknown

        init(overlay: AnimationClip.Overlay) {
            switch overlay {
            case .alert: self = .alert
            case .question: self = .question
            case .thinking: self = .thinking
            case .sleeping: self = .sleeping
            case .sweat: self = .error
            case .clock: self = .clock
            case .unknown: self = .unknown
            case .pullRequest(let ci, let attention): self = .pullRequest(ci, needsAttention: attention)
            case .helpers(let count): self = .helpers(count)
            }
        }

        var text: String {
            switch self {
            case .alert: "!"
            case .question: "?"
            case .thinking: "..."
            case .sleeping: "Zzz"
            case .error: "!!"
            case .pullRequest(let ci, _):
                switch ci {
                case .passing: "PR ✓"
                case .failing: "PR ✗"
                case .pending: "PR .."
                case .none: "PR"
                }
            case .clock: "⏱"
            case .helpers(let count): "×\(count)"
            case .unknown: "?"
            }
        }

        @MainActor var color: NSColor {
            switch self {
            case .alert, .question, .error: PlaceholderArt.hankoRed
            case .pullRequest(_, let attention) where attention: PlaceholderArt.hankoRed
            case .pullRequest(.passing, _): PlaceholderArt.doneGreen
            case .pullRequest, .clock: PlaceholderArt.amber
            case .thinking, .sleeping, .unknown, .helpers: PlaceholderArt.ink
            }
        }
    }

    let kind: Kind

    /// Box height; the tail adds `tailLength` toward the character and the bob lifts it `bob`.
    static let height: CGFloat = 13
    static let tailLength: CGFloat = 4
    static let bob: CGFloat = 1.5

    /// Box width for a kind (the widest is a pending PR, "PR ..").
    static func width(of kind: Kind) -> CGFloat { max(14, CGFloat(kind.text.count) * 7 + 6) }

    /// - Parameters:
    ///   - pointingAt: the character's center line, in bubble coordinates (its tail goes there,
    ///     clamped to the box).
    ///   - fromBelow: the bubble hangs below the character (on the floor): the tail points up.
    init(kind: Kind, pointingAt: CGFloat = 0, fromBelow: Bool = false, reduceMotion: Bool = false) {
        self.kind = kind
        super.init()
        let label = PlaceholderArt.label(kind.text, size: 9, color: kind.color, bold: true)
        let width = Self.width(of: kind)
        let background = SKShapeNode(rectOf: CGSize(width: width, height: Self.height), cornerRadius: 4)
        background.fillColor = .white
        background.strokeColor = kind.color
        background.lineWidth = 1
        let x = min(max(pointingAt, -width / 2 + 5), width / 2 - 5)
        let edge = (fromBelow ? 1 : -1) * Self.height / 2
        let tip = edge + (fromBelow ? 1 : -1) * Self.tailLength
        let tail = PlaceholderArt.polygon(
            [CGPoint(x: x - 2, y: edge), CGPoint(x: x + 2, y: edge), CGPoint(x: x, y: tip)], fill: .white,
            stroke: kind.color)
        tail.name = "tail"
        background.name = "box"
        addChild(tail)
        addChild(background)
        addChild(label)
        let bob = SKAction.sequence([
            .moveBy(x: 0, y: Self.bob, duration: 0.5), .moveBy(x: 0, y: -Self.bob, duration: 0.5),
        ])
        if !reduceMotion { run(.repeatForever(bob), withKey: "bob") }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
