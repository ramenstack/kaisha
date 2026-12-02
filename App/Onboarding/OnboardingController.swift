import AppKit
import KaishaCore
import SwiftUI

/// Shows onboarding on first run (and from the menu's Welcome Tour). Closing the window, Skip
/// and Open the Office all count as done; the state lives in Kaisha's Application Support.
@MainActor
final class OnboardingController: NSObject, NSWindowDelegate {
    static let shared = OnboardingController()

    private weak var store: Store?
    private var window: NSWindow?

    func showIfNeeded(store: Store) {
        self.store = store
        var forced = false
        #if DEBUG
            forced = ProcessInfo.processInfo.environment["KAISHA_DEBUG_ONBOARDING"] == "1"
        #endif
        if forced || Onboarding.isNeeded(appSupport: store.paths.appSupport) { show() }
    }

    func show() {
        guard let store else { return }
        if let window {
            NSApp.activate()
            window.makeKeyAndOrderFront(nil)
            return
        }
        let view = OnboardingView(
            store: store, onReviewEnhancedMode: { [weak self] in self?.openEnhancedMode() },
            onFinish: { [weak self] in self?.window?.close() })
        let hosting = NSHostingController(rootView: view)
        let window = NSWindow(contentViewController: hosting)
        window.title = "Welcome to Kaisha"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        // Size to the SwiftUI content before centering. Centered first, the window was still empty,
        // so its corner landed mid-screen and it grew right and up to the menu bar.
        window.setContentSize(hosting.view.fittingSize)
        window.center()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        // macOS 14+ may refuse `activate()` while you're working in another app, as when Kaisha is
        // started in the background (at login, by an updater, by a UI test). The window would then
        // open behind that app's windows, unseen: show it in front anyway, without taking the keyboard.
        window.orderFrontRegardless()
    }

    func windowWillClose(_ notification: Notification) {
        if let store {
            do {
                try Onboarding.markCompleted(appSupport: store.paths.appSupport)
            } catch {
                Log.ui.error("Couldn't save onboarding state: \(String(describing: error), privacy: .public)")
            }
        }
        window = nil
    }

    private func openEnhancedMode() {
        SettingsRouter.shared.open(.enhanced)
    }
}
