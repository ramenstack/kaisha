#if DEBUG
    import AppKit
    import KaishaCore
    import SpriteKit

    /// Debug builds only: when launched with `KAISHA_DEBUG_RENDER=/path/out.png`, renders the
    /// office scene to a PNG shortly after each change. Lets the office be verified without
    /// Screen Recording permission (e.g. `open --env KAISHA_DEBUG_RENDER=/tmp/o.png Kaisha.app`).
    @MainActor
    enum DebugRender {
        private static let target: URL? = ProcessInfo.processInfo.environment["KAISHA_DEBUG_RENDER"]
            .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
        private static var pending: Task<Void, Never>?

        static func scheduleRender(of scene: SKScene) {
            guard let target else { return }
            pending?.cancel()
            pending = Task { @MainActor [weak scene] in
                try? await Task.sleep(for: .seconds(1.5))
                guard !Task.isCancelled, let scene else { return }
                render(scene, to: target)
            }
        }

        private static func render(_ scene: SKScene, to url: URL) {
            guard let view = scene.view, let texture = view.texture(from: scene, crop: scene.frame) else {
                Log.ui.error("Debug render: scene not presented yet")
                return
            }
            let image = texture.cgImage()
            let scaled = NSImage(size: NSSize(width: image.width * 2, height: image.height * 2))
            scaled.lockFocus()
            NSGraphicsContext.current?.imageInterpolation = .none
            NSImage(cgImage: image, size: NSSize(width: image.width, height: image.height))
                .draw(in: NSRect(origin: .zero, size: scaled.size))
            scaled.unlockFocus()
            guard let tiff = scaled.tiffRepresentation,
                let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:])
            else { return }
            try? png.write(to: url, options: .atomic)
        }
    }
#endif
