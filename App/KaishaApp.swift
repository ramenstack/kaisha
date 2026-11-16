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
    }

    /// Relaunching Kaisha (Finder, Spotlight, `open`) while it runs brings the office back,
    /// even if the panel was closed — it's a menu bar app with no Dock icon to click.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panelController.show()
        return true
    }
}
