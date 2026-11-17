import KaishaCore
import SwiftUI

/// Settings window: General and Enhanced Mode tabs (FR-28; General grows in a later step).
struct SettingsView: View {
    let store: Store
    let panel: OfficePanelController

    var body: some View {
        TabView {
            GeneralSettingsView(store: store, panel: panel)
                .tabItem { Label("General", systemImage: "gearshape") }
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
                Toggle("Notify at 80% and 95% of plan limits", isOn: limitAlertsBinding)
                Text("Once per limit window. Needs Enhanced Mode for plan limits.")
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
