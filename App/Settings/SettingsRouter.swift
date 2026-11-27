import AppKit
import KaishaCore
import SwiftUI

/// Which Settings tab is showing, and the one way to open Settings (`kaisha://settings/enhanced`,
/// onboarding, the time card and the menu all go through `open(_:)`).
///
/// On macOS 14 and later, `showSettingsWindow:` no longer opens a SwiftUI `Settings` scene;
/// SwiftUI's `openSettings` action does. Views that are always on screen (the menu bar label)
/// hand that action to the router with `.capturesSettingsOpener()`, so AppKit callers can use it.
@MainActor
@Observable
final class SettingsRouter {
    enum Tab: Hashable { case general, enhanced }

    static let shared = SettingsRouter()

    var tab: Tab = .general
    @ObservationIgnored private var openAction: OpenSettingsAction?
    @ObservationIgnored private var openWindowAction: OpenWindowAction?
    @ObservationIgnored private var lastLinkOpen: Date?

    func capture(_ action: OpenSettingsAction, window: OpenWindowAction) {
        openAction = action
        openWindowAction = window
    }

    /// Opens the Waiting Room window (FR-32) in front.
    func openWaitingRoom() {
        NSApp.activate()
        openWindowAction?(id: WaitingRoomWindow.id)
    }

    /// Opens Settings in front (Kaisha is a menu bar app, so it activates itself first) on `tab`,
    /// or on the tab it last showed.
    /// A `kaisha://settings/…` link. Ignored within 2 s of the previous one, so a page or chat can't
    /// keep pulling Settings to the front.
    func openFromLink(_ tab: Tab, now: Date = Date()) {
        if let last = lastLinkOpen, now.timeIntervalSince(last) < 2 {
            Log.ui.notice("Ignored a repeated kaisha://settings link")
            return
        }
        lastLinkOpen = now
        open(tab)
    }

    func open(_ tab: Tab? = nil) {
        if let tab { self.tab = tab }
        NSApp.activate()
        if let openAction {
            openAction()
        } else if Self.performSettingsMenuItem() {
            Log.ui.notice("Opened Settings through the app menu (opener not captured yet)")
        } else {
            Log.ui.error("No Settings opener; falling back to showSettingsWindow:")
            NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
        }
    }

    /// SwiftUI wires the app menu's "Settings…" item (⌘,) to the Settings scene, even in a menu bar
    /// app whose menu is never shown. Used when no `openSettings` action has been captured.
    private static func performSettingsMenuItem() -> Bool {
        guard let menu = NSApp.mainMenu?.items.first?.submenu,
            let index = menu.items.firstIndex(where: {
                $0.keyEquivalent == "," && $0.keyEquivalentModifierMask.contains(.command)
            })
        else { return false }
        menu.performActionForItem(at: index)
        return true
    }
}

private struct CapturesSettingsOpener: ViewModifier {
    @Environment(\.openSettings) private var openSettings
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear { SettingsRouter.shared.capture(openSettings, window: openWindow) }
    }
}

extension View {
    /// Hands SwiftUI's `openSettings` action to `SettingsRouter` (apply to an always-present view).
    func capturesSettingsOpener() -> some View {
        modifier(CapturesSettingsOpener())
    }
}
