import KaishaCore
import SwiftUI

@main
struct KaishaApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        MenuBarExtra {
            MenuBarContent(store: appDelegate.store, panel: appDelegate.panelController)
        } label: {
            StatusBadge(store: appDelegate.store)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView(store: appDelegate.store, panel: appDelegate.panelController)
        }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    let store = Store()
    private(set) lazy var panelController = OfficePanelController(store: store)

    func applicationDidFinishLaunching(_ notification: Notification) {
        store.start()
        panelController.show()
        #if DEBUG
            renderGallery()
        #endif
    }

    #if DEBUG
        /// `KAISHA_DEBUG_GALLERY=/dir`: snapshots of settings surfaces for visual review.
        private func renderGallery() {
            let store = self.store
            DebugGallery.render("enhanced-mode", size: CGSize(width: 520, height: 720)) {
                EnhancedModeView(
                    model: EnhancedModeModel(paths: store.paths), health: store.snapshot.health, paths: store.paths)
            }
        }
    #endif

    /// Relaunching Kaisha (Finder, Spotlight, `open`) while it runs brings the office back,
    /// even if the panel was closed — it's a menu bar app with no Dock icon to click.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panelController.show()
        return true
    }
}
