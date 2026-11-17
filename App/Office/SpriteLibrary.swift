import KaishaCore
import SpriteKit

/// Loads character frames from the `Characters` sprite atlas when final art is bundled
/// (`docs/art/prompt-guide.md` names). Until then every lookup returns nil and the placeholder
/// figure plays instead — so dropping the atlas in needs no code changes (FR-20).
@MainActor
final class SpriteLibrary {
    static let shared = SpriteLibrary()

    private let atlas: SKTextureAtlas?
    private let names: Set<String>
    private var cache: [String: [SKTexture]] = [:]

    init(bundle: Bundle = .main) {
        if bundle.url(forResource: "Characters", withExtension: "atlasc") != nil {
            let atlas = SKTextureAtlas(named: "Characters")
            self.atlas = atlas
            names = Set(atlas.textureNames.map { $0.replacingOccurrences(of: ".png", with: "") })
        } else {
            atlas = nil
            names = []
        }
    }

    var hasArt: Bool { atlas != nil }

    /// All frames of a clip, or nil if any is missing (never a half-drawn animation).
    func frames(for clip: AnimationClip) -> [SKTexture]? {
        guard let atlas else { return nil }
        let key = clip.frameNames.first ?? ""
        if let cached = cache[key] { return cached }
        guard clip.frameNames.allSatisfy(names.contains) else { return nil }
        let textures = clip.frameNames.map { name -> SKTexture in
            let texture = atlas.textureNamed(name)
            texture.filteringMode = .nearest  // pixel art: nearest-neighbor only
            return texture
        }
        cache[key] = textures
        return textures
    }
}
