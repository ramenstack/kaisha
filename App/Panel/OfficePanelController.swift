import AppKit
import KaishaCore
import Observation
import SwiftUI

/// User-adjustable panel behavior, persisted in UserDefaults.
@MainActor
@Observable
final class PanelSettings {
    var scale: Int {
        didSet { UserDefaults.standard.set(scale, forKey: Keys.scale) }
    }
    var alwaysOnTop: Bool {
        didSet { UserDefaults.standard.set(alwaysOnTop, forKey: Keys.alwaysOnTop) }
    }
    /// 0.4–1.0 (FR-17).
    var opacity: Double {
        didSet { UserDefaults.standard.set(opacity, forKey: Keys.opacity) }
    }
    /// Clicks pass through to windows below (FR-17); turn off in Settings or the menu.
    var clickThrough: Bool {
        didSet { UserDefaults.standard.set(clickThrough, forKey: Keys.clickThrough) }
    }

    init() {
        let storedScale = UserDefaults.standard.integer(forKey: Keys.scale)
        scale = (1...3).contains(storedScale) ? storedScale : 2
        alwaysOnTop = UserDefaults.standard.object(forKey: Keys.alwaysOnTop) as? Bool ?? true
        opacity = min(1, max(0.4, UserDefaults.standard.object(forKey: Keys.opacity) as? Double ?? 1))
        clickThrough = UserDefaults.standard.bool(forKey: Keys.clickThrough)
    }

    private enum Keys {
        static let scale = "panel.scale"
        static let alwaysOnTop = "panel.alwaysOnTop"
        static let opacity = "panel.opacity"
        static let clickThrough = "panel.clickThrough"
    }
}

/// Owns the office panel window and its SpriteKit scene.
@MainActor
final class OfficePanelController: NSObject, NSWindowDelegate {
    let store: Store
    let scene = OfficeScene()
    let settings = PanelSettings()
    let interaction: OfficeInteraction
    private var panel: OfficePanel?

    init(store: Store) {
        self.store = store
        interaction = OfficeInteraction(store: store)
        super.init()
        observeSettings()
        // Reduce Transparency (System Settings → Accessibility → Display) makes the panel opaque.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification, object: nil, queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.applySettings() }
        }
    }

    /// The panel's alpha: the user's opacity, unless Reduce Transparency is on.
    private var panelAlpha: CGFloat {
        NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency ? 1 : settings.opacity
    }

    var isVisible: Bool { panel?.isVisible ?? false }

    func show() {
        let panel = panel ?? makePanel()
        self.panel = panel
        panel.orderFrontRegardless()
        scene.isPaused = false
    }

    /// Key without activating the app (non-activating panel), so the office gets keyboard input.
    func makeKey() {
        panel?.makeKey()
    }

    func toggle() {
        if isVisible { panel?.orderOut(nil) } else { show() }
    }

    static func contentSize(scale: Int) -> NSSize {
        NSSize(width: OfficeLayout.canvas.width * CGFloat(scale), height: OfficeLayout.canvas.height * CGFloat(scale))
    }

    private func makePanel() -> OfficePanel {
        let panel = OfficePanel(contentRect: NSRect(origin: .zero, size: Self.contentSize(scale: settings.scale)))
        panel.contentView = NSHostingView(
            rootView: OfficeView(
                store: store, scene: scene, settings: settings, controller: self, interaction: interaction))
        panel.delegate = self
        panel.level = settings.alwaysOnTop ? .floating : .normal
        if !panel.setFrameUsingName("KaishaOfficePanel") {
            positionBottomRight(panel)
        }
        panel.setFrameAutosaveName("KaishaOfficePanel")
        panel.setContentSize(Self.contentSize(scale: settings.scale))
        panel.alphaValue = panelAlpha
        panel.ignoresMouseEvents = settings.clickThrough
        return panel
    }

    private func positionBottomRight(_ panel: NSPanel) {
        guard let visible = NSScreen.main?.visibleFrame else { return }
        let size = panel.frame.size
        panel.setFrameOrigin(NSPoint(x: visible.maxX - size.width - 20, y: visible.minY + 20))
    }

    private func observeSettings() {
        withObservationTracking {
            _ = settings.scale
            _ = settings.alwaysOnTop
            _ = settings.opacity
            _ = settings.clickThrough
        } onChange: { [weak self] in
            Task { @MainActor in
                self?.applySettings()
                self?.observeSettings()
            }
        }
    }

    private func applySettings() {
        guard let panel else { return }
        panel.level = settings.alwaysOnTop ? .floating : .normal
        panel.alphaValue = panelAlpha
        panel.ignoresMouseEvents = settings.clickThrough
        let old = panel.frame
        panel.setContentSize(Self.contentSize(scale: settings.scale))
        // Keep the top-left corner fixed while resizing.
        panel.setFrameTopLeftPoint(NSPoint(x: old.minX, y: old.maxY))
    }

    // MARK: NSWindowDelegate

    func windowDidChangeOcclusionState(_ notification: Notification) {
        guard let panel else { return }
        #if DEBUG
            if DebugRender.isActive { return }
        #endif
        scene.isPaused = !panel.occlusionState.contains(.visible)
    }

    func windowWillClose(_ notification: Notification) {
        scene.isPaused = true
    }
}
