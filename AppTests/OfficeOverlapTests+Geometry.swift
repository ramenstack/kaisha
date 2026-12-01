import SpriteKit

@testable import Kaisha

/// Measuring what a scene draws: painted extents, the character art, z, visibility.
extension OfficeOverlapTests {
    /// What a node and its children paint, in its parent's coordinates: shape paths plus half
    /// their stroke (SpriteKit's `frame` adds antialiasing margin that is never painted), label
    /// and sprite frames.
    static func painted(_ node: SKNode) -> CGRect {
        func toParent(_ rect: CGRect) -> CGRect {
            guard !rect.isNull else { return .null }
            return CGRect(
                x: rect.minX * node.xScale, y: rect.minY * node.yScale, width: rect.width * node.xScale,
                height: rect.height * node.yScale
            ).standardized.offsetBy(dx: node.position.x, dy: node.position.y)
        }
        var own = CGRect.null
        if let shape = node as? SKShapeNode, let path = shape.path, !path.isEmpty {
            let stroke = shape.strokeColor.alphaComponent > 0 ? shape.lineWidth / 2 : 0
            own = toParent(path.boundingBoxOfPath.insetBy(dx: -stroke, dy: -stroke))
        } else if node is SKLabelNode || node is SKSpriteNode {
            own = node.frame
        }
        let children = node.children.filter { !$0.isHidden }.reduce(CGRect.null) { $0.union(painted($1)) }
        return own.union(toParent(children))
    }

    /// The figure as drawn, around the feet: the opaque pixels of the character art (every frame
    /// of every clip, mirrored with the sprite), or the placeholder shapes without art.
    static func body(of character: SalarymanNode) -> CGRect {
        guard !character.sprite.isHidden, let art = artBounds else {
            return character.figure.calculateAccumulatedFrame()
        }
        guard character.sprite.xScale < 0 else { return art }
        return CGRect(x: -art.maxX, y: art.minY, width: art.width, height: art.height)
    }

    /// Union of the opaque pixels of every `Characters` atlas frame, in points around the feet
    /// anchor (16, 4). Nil without art.
    static let artBounds: CGRect? = {
        guard SpriteLibrary.shared.hasArt else { return nil }
        let atlas = SKTextureAtlas(named: "Characters")
        var union = CGRect.null
        for name in atlas.textureNames {
            let texture = atlas.textureNamed(name)
            let image = texture.cgImage()
            let (width, height) = (image.width, image.height)
            guard width > 0, height > 0 else { continue }
            var pixels = [UInt8](repeating: 0, count: width * height * 4)
            let drawn = pixels.withUnsafeMutableBytes { buffer -> Bool in
                guard
                    let context = CGContext(
                        data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                        bytesPerRow: width * 4, space: CGColorSpaceCreateDeviceRGB(),
                        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
                else { return false }
                context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
                return true
            }
            guard drawn else { continue }
            // Row 0 of the buffer is the top of the image.
            var box = (minX: width, maxX: -1, minY: height, maxY: -1)
            for row in 0..<height {
                for column in 0..<width where pixels[(row * width + column) * 4 + 3] > 0 {
                    box = (min(box.minX, column), max(box.maxX, column), min(box.minY, row), max(box.maxY, row))
                }
            }
            guard box.maxX >= 0 else { continue }
            let size = texture.size()
            let scale = (x: size.width / CGFloat(width), y: size.height / CGFloat(height))
            // Feet anchor at (16, 4) from the bottom-left of the 32×48 frame.
            let anchor = CGPoint(x: size.width / 2, y: size.height * 4 / 48)
            let rect = CGRect(
                x: CGFloat(box.minX) * scale.x - anchor.x,
                y: (CGFloat(height - 1 - box.maxY)) * scale.y - anchor.y,
                width: CGFloat(box.maxX - box.minX + 1) * scale.x,
                height: CGFloat(box.maxY - box.minY + 1) * scale.y)
            union = union.union(rect)
        }
        return union.isNull ? nil : union
    }()

    // MARK: Helpers

    static func plateText(_ character: SalarymanNode) -> String? {
        for child in character.children {
            guard let plate = child as? SKShapeNode else { continue }
            if let label = plate.children.compactMap({ $0 as? SKLabelNode }).first { return label.text }
        }
        return nil
    }

    static func intersects(_ lhs: CGRect, _ rhs: CGRect) -> Bool {
        let overlap = lhs.intersection(rhs)
        return !overlap.isNull && overlap.width > 0.01 && overlap.height > 0.01
    }

    /// Floor distance in tiles between two feet positions.
    static func gridDistance(_ lhs: CGPoint, _ rhs: CGPoint) -> CGFloat {
        let du = (rhs.x - lhs.x) / (IsoGrid.tileWidth / 2)
        let dv = (lhs.y - rhs.y) / (IsoGrid.tileHeight / 2)
        return hypot((du + dv) / 2, (dv - du) / 2)
    }

    static func frame(_ node: SKNode, in scene: SKScene) -> CGRect {
        let frame = node.calculateAccumulatedFrame()
        guard let parent = node.parent, parent !== scene else { return frame }
        let origin = parent.convert(frame.origin, to: scene)
        return CGRect(origin: origin, size: frame.size)
    }

    static func globalZ(_ node: SKNode) -> CGFloat {
        var z: CGFloat = 0
        var current: SKNode? = node
        while let next = current, !(next is SKScene) {
            z += next.zPosition
            current = next.parent
        }
        return z
    }

    static func isVisible(_ node: SKNode) -> Bool {
        var current: SKNode? = node
        while let next = current {
            if next.isHidden || next.alpha <= 0.01 { return false }
            current = next.parent
        }
        return true
    }

    static func hasAncestor<T>(_ node: SKNode, ofType: T.Type) -> Bool {
        var current = node.parent
        while let next = current {
            if next is T { return true }
            current = next.parent
        }
        return false
    }
}
