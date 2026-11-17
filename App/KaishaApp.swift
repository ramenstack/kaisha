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
        store.alerts.register()
        store.alerts.onFocus = { [weak self] id in
            guard let self, let session = self.store.snapshot.allSessions.first(where: { $0.id == id }) else { return }
            self.panelController.interaction.focus(session)
        }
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
            let now = Date()
            let sample = PlanLimits(
                rootId: "default", capturedAt: now,
                fiveHour: .init(usedPercentage: 83, resetsAt: now.addingTimeInterval(2 * 3600 + 14 * 60)),
                sevenDay: .init(usedPercentage: 21, resetsAt: now.addingTimeInterval(3 * 86400)))
            DebugGallery.render("time-card", size: CGSize(width: 340, height: 150)) {
                TimeCardView(card: TimeCard.make(limits: sample, enhancedModeOn: true, now: now)).padding(10)
            }
            DebugGallery.render("time-card-off", size: CGSize(width: 340, height: 90)) {
                TimeCardView(card: TimeCard.make(limits: nil, enhancedModeOn: false, now: now)).padding(10)
            }
            DebugGallery.render("session-card", size: CGSize(width: 300, height: 190), delay: .seconds(10)) {
                if let session = store.snapshot.allSessions.first(where: { $0.usage != nil })
                    ?? store.snapshot.allSessions.first
                {
                    SessionCardView(session: session, displayName: session.plateLabel, paths: store.paths).padding(10)
                }
            }
            DebugGallery.render("menu", size: CGSize(width: 340, height: 820), delay: .seconds(12)) {
                MenuBarContent(store: store, panel: self.panelController)
            }
            DebugGallery.render("enhanced-mode", size: CGSize(width: 520, height: 720)) {
                EnhancedModeView(
                    model: EnhancedModeModel(paths: store.paths, onChange: { store.refreshEnhancedMode() }),
                    health: store.snapshot.health, paths: store.paths)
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
