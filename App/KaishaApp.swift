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

        Window("Kaisha Diagnostics", id: "diagnostics") {
            DiagnosticsView(store: appDelegate.store)
        }
        .defaultSize(width: 620, height: 640)

        Window("Waiting Room", id: WaitingRoomWindow.id) {
            WaitingRoomView(store: appDelegate.store, panel: appDelegate.panelController)
        }
        .defaultSize(width: 560, height: 780)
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
        if !SimulatorController.startFromEnvironment(store: store) { store.start() }
        // `KAISHA_PERF_PANEL=hidden` (perf audit): measure with the panel never shown.
        if ProcessInfo.processInfo.environment["KAISHA_PERF_PANEL"] != "hidden" { panelController.show() }
        OnboardingController.shared.showIfNeeded(store: store)
        Updater.shared.start()
        #if DEBUG
            renderGallery()
            renderPhaseOneOneChecks()
            if DebugRender.waitingTarget != nil {
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(3))
                    SettingsRouter.shared.openWaitingRoom()
                }
            }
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
            DebugGallery.render("time-card-no-terminal", size: CGSize(width: 340, height: 100)) {
                TimeCardView(
                    card: TimeCard.make(limits: nil, enhancedModeOn: true, terminalSessionOpen: false, now: now)
                ).padding(10)
            }
            DebugGallery.render("session-card", size: CGSize(width: 300, height: 210), delay: .seconds(10)) {
                if let session = store.snapshot.allSessions.first(where: { $0.usage != nil })
                    ?? store.snapshot.allSessions.first
                {
                    SessionCardView(session: session, displayName: session.plateLabel, paths: store.paths).padding(10)
                }
            }
            for (name, size) in [
                ("widget-small", CGSize(width: 170, height: 170)), ("widget-medium", CGSize(width: 364, height: 170)),
                ("widget-large", CGSize(width: 364, height: 382)),
            ] {
                DebugGallery.render(name, size: size, delay: .seconds(8)) {
                    let snapshot = WidgetSnapshot(office: store.snapshot)
                    Group {
                        switch name {
                        case "widget-small": SmallOfficeView(snapshot: snapshot)
                        case "widget-medium": MediumOfficeView(snapshot: snapshot)
                        default: LargeOfficeView(snapshot: snapshot)
                        }
                    }
                    .padding(14)
                }
            }
            DebugGallery.render("diagnostics", size: CGSize(width: 620, height: 760), delay: .seconds(10)) {
                DiagnosticsView(store: store)
            }
            DebugGallery.render("settings-general", size: CGSize(width: 520, height: 900), delay: .seconds(4)) {
                GeneralSettingsView(store: store, panel: self.panelController)
            }
            DebugGallery.render("menu", size: CGSize(width: 340, height: 820), delay: .seconds(12)) {
                MenuBarContent(store: store, panel: self.panelController)
            }
            DebugGallery.render("waiting-room", size: CGSize(width: 560, height: 780), delay: .seconds(8)) {
                WaitingRoomView(store: store, panel: self.panelController)
            }
            DebugGallery.render("enhanced-mode", size: CGSize(width: 520, height: 720)) {
                EnhancedModeView(
                    model: EnhancedModeModel(paths: store.paths, onChange: { store.refreshEnhancedMode() }),
                    health: store.snapshot.health, paths: store.paths)
            }
        }
    #endif

    #if DEBUG
        /// Onboarding pages for the gallery, and `KAISHA_DEBUG_REPORT=/dir`: exports today's
        /// report into `/dir` once the office has run for a bit (isolated verification runs).
        private func renderPhaseOneOneChecks() {
            let store = self.store
            for page in OnboardingView.Page.allCases {
                DebugGallery.render("onboarding-\(page.rawValue + 1)", size: CGSize(width: 560, height: 620)) {
                    OnboardingView(store: store, onReviewEnhancedMode: {}, onFinish: {}, page: page)
                }
            }
            if let folder = ProcessInfo.processInfo.environment["KAISHA_DEBUG_REPORT"], !folder.isEmpty {
                // Debug: export today's report into `folder` once the office has run for a bit.
                Task { @MainActor in
                    try? await Task.sleep(for: .seconds(20))
                    if let report = await store.officeReport() {
                        _ = try? ReportExporter.write(report, to: URL(fileURLWithPath: folder, isDirectory: true))
                    }
                }
            }
        }
    #endif

    /// `kaisha://focus?session=…`, `kaisha://open`, `kaisha://settings/enhanced` (PRD §12.3).
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            switch KaishaURL.parse(url) {
            case .focus(let id):
                // Only live sessions; unknown ids are ignored.
                if let session = store.snapshot.allSessions.first(where: { $0.id == id }) {
                    panelController.interaction.focus(session)
                } else {
                    panelController.show()
                }
            case .open:
                panelController.show()
            case .settings(let tab):
                SettingsRouter.shared.openFromLink(tab == "enhanced" ? .enhanced : .general)
            case nil:
                Log.ui.notice("Ignored an unrecognized kaisha:// URL")
            }
        }
    }

    /// Relaunching Kaisha (Finder, Spotlight, `open`) while it runs brings the office back,
    /// even if the panel was closed — it's a menu bar app with no Dock icon to click.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        panelController.show()
        return true
    }
}
