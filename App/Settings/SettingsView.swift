import KaishaCore
import SwiftUI

/// Phase 0 settings: panel behavior plus read-only source health. Full settings land in Phase 1 (FR-28).
struct SettingsView: View {
    let store: Store
    let panel: OfficePanelController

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
            Section("Claude Code") {
                ForEach(store.paths.claudeRoots) { root in
                    LabeledContent(root.label, value: store.paths.abbreviate(root.path.path))
                }
                LabeledContent("claude CLI", value: health.claudeCLIPath.map(store.paths.abbreviate) ?? "Not found")
                LabeledContent("Agents status", value: health.agentsLastError ?? "OK")
            }
        }
        .formStyle(.grouped)
        .frame(width: 420)
        .padding(.vertical, 8)
    }
}
