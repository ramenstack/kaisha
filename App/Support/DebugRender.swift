#if DEBUG
    import AppKit
    import KaishaCore
    import SpriteKit
    import SwiftUI

    /// Debug builds only: when launched with `KAISHA_DEBUG_RENDER=/path/out.png`, renders the
    /// office scene to a PNG shortly after each change. Lets the office be verified without
    /// Screen Recording permission (e.g. `open --env KAISHA_DEBUG_RENDER=/tmp/o.png Kaisha.app`).
    @MainActor
    enum DebugRender {
        private static let target: URL? = ProcessInfo.processInfo.environment["KAISHA_DEBUG_RENDER"]
            .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
        private static var pending: Task<Void, Never>?

        /// While rendering for review, keep the scene running even if the panel is occluded.
        static var isActive: Bool { target != nil }

        /// `KAISHA_DEBUG_REDUCE_MOTION=1`: instant moves and still poses, so offscreen renders show
        /// final positions even when the display is asleep and no frames are drawn.
        static let forceReduceMotion = ProcessInfo.processInfo.environment["KAISHA_DEBUG_REDUCE_MOTION"] == "1"

        /// `KAISHA_DEBUG_SKY=day|dusk|night`: pins the window skyline for renders.
        static let forcedSkyPhase = ProcessInfo.processInfo.environment["KAISHA_DEBUG_SKY"].flatMap(
            SkyPhase.init(rawValue:))

        /// Throttled (not debounced), so a constantly changing office — the simulator — still renders.
        static func scheduleRender(of scene: SKScene) {
            guard let target, pending == nil else { return }
            pending = Task { @MainActor [weak scene] in
                try? await Task.sleep(for: .seconds(1.5))
                pending = nil
                guard let scene else { return }
                render(scene, to: target)
            }
        }

        /// `KAISHA_DEBUG_RENDER_WAITING=/path/out.png`: opens the Waiting Room window at launch and
        /// renders its floor scene there (FR-32).
        static let waitingTarget: URL? = ProcessInfo.processInfo.environment["KAISHA_DEBUG_RENDER_WAITING"]
            .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
        private static var pendingWaiting: Task<Void, Never>?

        static func scheduleWaitingRoomRender(of scene: SKScene) {
            guard let waitingTarget, pendingWaiting == nil else { return }
            pendingWaiting = Task { @MainActor [weak scene] in
                try? await Task.sleep(for: .seconds(1.5))
                pendingWaiting = nil
                guard let scene else { return }
                render(scene, to: waitingTarget)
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

    /// Debug builds only: with `KAISHA_DEBUG_GALLERY=/dir`, renders SwiftUI surfaces to
    /// `/dir/<name>-light.png` and `-dark.png` through an offscreen window, so AppKit-backed
    /// controls render too (unlike `ImageRenderer`) and no Screen Recording permission is needed.
    @MainActor
    enum DebugGallery {
        static let directory: URL? = ProcessInfo.processInfo.environment["KAISHA_DEBUG_GALLERY"]
            .flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0, isDirectory: true) }

        /// Builds the view after `delay` (so live data has arrived), then snapshots it light and dark.
        static func render<Content: View>(
            _ name: String, size: CGSize, delay: Duration = .seconds(3),
            @ViewBuilder _ view: @escaping @MainActor () -> Content
        ) {
            guard let directory else { return }
            Task { @MainActor in
                try? await Task.sleep(for: delay)
                let content = AnyView(view())
                for (suffix, appearance) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
                    let window = NSWindow(
                        contentRect: NSRect(origin: CGPoint(x: -20_000, y: -20_000), size: size),
                        styleMask: [.borderless], backing: .buffered, defer: false)
                    window.appearance = NSAppearance(named: appearance)
                    let host = NSHostingView(rootView: content.background(Theme.surface))
                    host.frame = NSRect(origin: .zero, size: size)
                    window.contentView = host
                    window.orderFrontRegardless()
                    try? await Task.sleep(for: .seconds(1))
                    host.layoutSubtreeIfNeeded()
                    guard let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { continue }
                    host.cacheDisplay(in: host.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?
                        .write(to: directory.appending(path: "\(name)-\(suffix).png"), options: .atomic)
                    window.orderOut(nil)
                }
            }
        }
    }
#endif
