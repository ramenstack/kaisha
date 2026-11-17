import KaishaCore
import SpriteKit

/// Recolors character sprites from the palette-swap map (`palette-swap.json`, art guide §1.1):
/// every pixel painted with a hair, suit or tie key color becomes the matching shade of the
/// session's variant. One shader is shared by every salaryman (key colors are uniforms; each
/// node's targets are attributes), so SpriteKit can still batch the draws.
@MainActor
enum PaletteSwapShader {
    /// The map bundled with the app; nil if it's missing or invalid (sprites then draw as painted).
    static let map: PaletteSwap? = {
        guard let url = Bundle.main.url(forResource: "palette-swap", withExtension: "json") else {
            Log.ui.error("palette-swap.json is not in the app bundle")
            return nil
        }
        do {
            return try PaletteSwap(json: Data(contentsOf: url))
        } catch {
            Log.ui.error("palette-swap.json is invalid: \(String(describing: error), privacy: .public)")
            return nil
        }
    }()

    private static let shader: SKShader? = map.map { map in
        let keys = map.keys
        let checks = keys.indices.map { index in
            "if (distance(rgb, u_key\(index)) < 0.01) { rgb = a_swap\(index); }"
        }
        let source = """
            void main() {
                vec4 color = texture2D(u_texture, v_tex_coord);
                if (color.a > 0.5) {
                    vec3 rgb = color.rgb / color.a;
                    \(checks.joined(separator: "\n            else "))
                    color = vec4(rgb * color.a, color.a);
                }
                gl_FragColor = color * v_color_mix.a;
            }
            """
        let shader = SKShader(source: source)
        shader.uniforms = keys.enumerated().map { SKUniform(name: "u_key\($0.offset)", vectorFloat3: $0.element.unit) }
        shader.attributes = keys.indices.map { SKAttribute(name: "a_swap\($0)", type: .vectorFloat3) }
        return shader
    }

    /// Dresses `sprite` for one session: its hair and suit, its project's tie.
    static func apply(to sprite: SKSpriteNode, project: String, session: String) {
        guard let map, let shader else { return }
        sprite.shader = shader
        for (index, color) in map.targets(project: project, session: session).enumerated() {
            sprite.setValue(SKAttributeValue(vectorFloat3: color.unit), forAttribute: "a_swap\(index)")
        }
    }

    /// The project's tie color (also used by the shape placeholder figure).
    static func tieColor(project: String) -> NSColor {
        guard let color = map?.variant(.tie, project: project, session: "")?.colors.first else {
            return NSColor(hex: 0x4B5BB8)
        }
        return NSColor(hex: UInt32(color.red) << 16 | UInt32(color.green) << 8 | UInt32(color.blue))
    }
}
