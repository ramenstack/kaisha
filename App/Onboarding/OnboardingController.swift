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
        let window = NSWindow(contentViewController: NSHostingController(rootView: view))
        window.title = "Welcome to Kaisha"
        window.styleMask = [.titled, .closable]
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        self.window = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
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
        SettingsRouter.shared.tab = .enhanced
        NSApp.activate()
        NSApp.sendAction(Selector(("showSettingsWindow:")), to: nil, from: nil)
    }
}
