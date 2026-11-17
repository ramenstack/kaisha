import Foundation
import Testing

@testable import KaishaCore

@Suite("Animation catalog")
struct AnimationCatalogTests {
    /// Frame file names listed in the art spec (`docs/art/prompt-guide.md` §3.5).
    static func specFrames() throws -> Set<String> {
        let guide = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().appending(path: "docs/art/prompt-guide.md")
        let text = try String(contentsOf: guide, encoding: .utf8)
        var frames = Set<String>()
        // `salaryman_typing_sw_01..04.png` → 01…04
        let pattern = /salaryman_([a-z]+)_(sw|ne)_(\d\d)\.\.(\d\d)\.png/
        for match in text.matches(of: pattern) {
            guard let first = Int(match.3), let last = Int(match.4) else { continue }
            for index in first...last {
                frames.insert("salaryman_\(match.1)_\(match.2)_\(String(format: "%02d", index))")
            }
        }
        return frames
    }

    @Test("every clip's frames are named exactly as the art spec lists them")
    func matchesArtSpec() throws {
        let spec = try Self.specFrames()
        #expect(spec.count > 40)
        for clip in AnimationCatalog.allClips {
            for name in clip.frameNames {
                #expect(spec.contains(name), "\(name) is not in the art spec")
            }
        }
    }

    @Test("places per PRD §9.5")
    func places() {
        let pr = PRStatus(number: 1, url: nil, title: "", ci: .failing, review: .none, checkedAt: .t0)
        #expect(AnimationCatalog.clip(for: .running(target: nil)).place == .copier)
        #expect(AnimationCatalog.clip(for: .reading(target: nil)).place == .filing)
        #expect(AnimationCatalog.clip(for: .compacting).place == .shredder)
        #expect(AnimationCatalog.clip(for: .rateLimited(resetsAt: nil)).place == .timeClock)
        #expect(AnimationCatalog.clip(for: .needsPermission(tool: nil)).place == .bucho)
        #expect(AnimationCatalog.clip(for: .arriving).place == .elevator)
        #expect(AnimationCatalog.clip(for: .coding(target: nil)).place == .desk)
        #expect(AnimationCatalog.clip(for: .waitingOnPR(pr)).overlay == .pullRequest(.failing, needsAttention: true))
        #expect(AnimationCatalog.clip(for: .delegating(count: 3)).overlay == .helpers(3))
        #expect(AnimationCatalog.clip(for: .done).loops == false)
    }
}
