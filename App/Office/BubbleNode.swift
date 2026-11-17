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

    init(kind: Kind, reduceMotion: Bool = false) {
        self.kind = kind
        super.init()
        let label = PlaceholderArt.label(kind.text, size: 9, color: kind.color, bold: true)
        let width = max(14, CGFloat(kind.text.count) * 7 + 6)
        let background = SKShapeNode(rectOf: CGSize(width: width, height: 13), cornerRadius: 4)
        background.fillColor = .white
        background.strokeColor = kind.color
        background.lineWidth = 1
        let tail = PlaceholderArt.polygon(
            [CGPoint(x: -2, y: -6), CGPoint(x: 2, y: -6), CGPoint(x: 0, y: -10)], fill: .white, stroke: kind.color)
        addChild(tail)
        addChild(background)
        addChild(label)
        let bob = SKAction.sequence([
            .moveBy(x: 0, y: 1.5, duration: 0.5), .moveBy(x: 0, y: -1.5, duration: 0.5),
        ])
        if !reduceMotion { run(.repeatForever(bob), withKey: "bob") }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not supported") }
}
