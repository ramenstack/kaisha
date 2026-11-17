import KaishaCore
import SwiftUI

/// Settings window: General and Enhanced Mode tabs (FR-28; General grows in a later step).
struct SettingsView: View {
    let store: Store
    let panel: OfficePanelController

    @Bindable private var router = SettingsRouter.shared

    var body: some View {
        TabView(selection: $router.tab) {
            GeneralSettingsView(store: store, panel: panel)
                .tabItem { Label("General", systemImage: "gearshape") }
                .tag(SettingsRouter.Tab.general)
            EnhancedModeView(
                model: EnhancedModeModel(paths: store.paths, onChange: { store.refreshEnhancedMode() }),
                health: store.snapshot.health, paths: store.paths
            )
            .tabItem { Label("Enhanced Mode", systemImage: "bolt.horizontal.circle") }
        }
        .frame(width: 520, height: 560)
    }
}

/// Panel behavior plus read-only source health.
struct GeneralSettingsView: View {
    let store: Store
    let panel: OfficePanelController
    @AppStorage(LimitAlerts.enabledKey) private var limitAlerts = false
    @AppStorage(AlertCenter.Keys.notifyNeedsYou) private var notifyNeedsYou = false
    @AppStorage(AlertCenter.Keys.notifyPR) private var notifyPR = false
    @AppStorage(AlertCenter.Keys.sound) private var sound = false

    private func alertBinding(_ key: String) -> Binding<Bool> {
        Binding(
            get: { key == AlertCenter.Keys.notifyNeedsYou ? notifyNeedsYou : notifyPR },
            set: { enabled in
                if key == AlertCenter.Keys.notifyNeedsYou { notifyNeedsYou = enabled } else { notifyPR = enabled }
                if enabled { AlertCenter.requestPermission() }
            })
    }

    private var limitAlertsBinding: Binding<Bool> {
        Binding(
            get: { limitAlerts },
            set: { enabled in
                limitAlerts = enabled
                if enabled { LimitAlerts.requestPermission() }
            })
    }

    var body: some View {
        @Bindable var settings = panel.settings
        let health = store.snapshot.health
        Form {
            Section("Office panel") {
                Picker("Scale", selection: $settings.scale) {
                    Text("1×").tag(1)
                    Text("2×").tag(2)
                    Text("3×").tag(3)
                }
                .pickerStyle(.segmented)
                Toggle("Always on top", isOn: $settings.alwaysOnTop)
            }
            Section("Alerts") {
                Toggle("Notify when a session needs you", isOn: alertBinding(AlertCenter.Keys.notifyNeedsYou))
                Toggle("Play a sound when a session needs you", isOn: $sound)
                Toggle("Notify when CI fails or changes are requested", isOn: alertBinding(AlertCenter.Keys.notifyPR))
                Toggle("Notify at 80% and 95% of plan limits", isOn: limitAlertsBinding)
                Text(
                    "Off by default — the agent CLI sends its own notifications too. Notifications wait 3 s and respect Focus modes."
                )
                .font(.caption).foregroundStyle(Theme.textMuted)
            }
            Section("Claude Code") {
                ForEach(store.paths.claudeRoots) { root in
                    LabeledContent(root.label, value: store.paths.abbreviate(root.path.path))
                }
                LabeledContent("claude CLI", value: health.claudeCLIPath.map(store.paths.abbreviate) ?? "Not found")
                LabeledContent("Agents status", value: health.agentsLastError ?? "OK")
            }
        }
        .formStyle(.grouped)
    }
}

/// Which Settings tab is showing (`kaisha://settings/enhanced` opens Enhanced Mode).
@MainActor
@Observable
final class SettingsRouter {
    enum Tab: Hashable { case general, enhanced }
    static let shared = SettingsRouter()
    var tab: Tab = .general
}
