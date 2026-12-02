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
            // Every tab needs a tag: with `selection:` bound, an untagged tab can't be selected.
            .tag(SettingsRouter.Tab.enhanced)
        }
        .frame(width: 520, height: 560)
    }
}

/// Panel behavior plus read-only source health.
struct GeneralSettingsView: View {
    let store: Store
    let panel: OfficePanelController
    @AppStorage(LimitAlerts.enabledKey) private var limitAlerts = false
    @AppStorage(Store.Keys.limitsCheck) private var limitsCheck = false
    @AppStorage(AlertCenter.Keys.notifyNeedsYou) private var notifyNeedsYou = false
    @AppStorage(AlertCenter.Keys.notifyPR) private var notifyPR = false
    @AppStorage(AlertCenter.Keys.sound) private var sound = false
    @AppStorage(Store.Keys.napMinutes) private var napMinutes = 15
    @AppStorage(Store.Keys.waitingRoomHours) private var waitingRoomHours = WaitingRoom.defaultHours
    @AppStorage(Store.Keys.waitingRoomRemoveHours) private var waitingRoomRemoveHours = WaitingRoom.defaultRemoveHours
    @AppStorage(Updater.betaKey) private var betaUpdates = false
    @Bindable private var updater = Updater.shared
    @AppStorage(Store.Keys.privacy) private var privacy = ToolTargetPrivacy.redacted.rawValue
    @State private var launchAtLogin = LaunchAtLogin.isEnabled

    private var launchAtLoginBinding: Binding<Bool> {
        Binding(get: { launchAtLogin }, set: { launchAtLogin = LaunchAtLogin.set($0) })
    }

    private func alertBinding(_ key: String) -> Binding<Bool> {
        Binding(
            get: { key == AlertCenter.Keys.notifyNeedsYou ? notifyNeedsYou : notifyPR },
            set: { enabled in
                if key == AlertCenter.Keys.notifyNeedsYou { notifyNeedsYou = enabled } else { notifyPR = enabled }
                if enabled { store.alerts.requestPermission() }
            })
    }

    private var waitingRoomBinding: Binding<Bool> {
        Binding(
            get: { waitingRoomHours > 0 },
            set: { waitingRoomHours = $0 ? WaitingRoom.defaultHours : 0 })
    }

    private var limitAlertsBinding: Binding<Bool> {
        Binding(
            get: { limitAlerts },
            set: { enabled in
                limitAlerts = enabled
                if enabled { store.alerts.requestPermission() }
            })
    }

    /// Plan-limit checks (ADR-0007) go through the Store, which tells the pipeline.
    private var limitsCheckBinding: Binding<Bool> {
        Binding(get: { limitsCheck }, set: { store.setLimitsCheck(enabled: $0) })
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
                Slider(value: $settings.opacity, in: 0.4...1) { Text("Opacity") }
                if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
                    Text("Reduce Transparency is on, so the panel stays opaque.")
                        .font(.caption).foregroundStyle(Theme.textMuted)
                }
                Toggle("Click-through (clicks reach the windows below)", isOn: $settings.clickThrough)
            }
            Section("Office") {
                Stepper(value: $napMinutes, in: 5...120, step: 5) {
                    LabeledContent("Nap after idle", value: "\(napMinutes) min")
                }
                Toggle("Waiting room for quiet sessions", isOn: waitingRoomBinding)
                if waitingRoomHours > 0 {
                    Stepper(value: $waitingRoomHours, in: WaitingRoom.hours) {
                        LabeledContent("Move there after", value: "\(waitingRoomHours) h quiet")
                    }
                    Toggle(
                        "Remove from the waiting room after a while",
                        isOn: Binding(
                            get: { waitingRoomRemoveHours > 0 },
                            set: { waitingRoomRemoveHours = $0 ? WaitingRoom.defaultRemoveHours : 0 }))
                    if waitingRoomRemoveHours > 0 {
                        Stepper(value: $waitingRoomRemoveHours, in: WaitingRoom.removeHours, step: 6) {
                            LabeledContent("Remove after", value: "\(waitingRoomRemoveHours) h there")
                        }
                    }
                }
                Text(
                    "Sessions with no activity for this long leave their desks for the waiting room (待合室). "
                        + "Any activity brings them back."
                )
                .font(.caption).foregroundStyle(Theme.textMuted)
                Picker("Tool details", selection: $privacy) {
                    Text("Hidden").tag(ToolTargetPrivacy.off.rawValue)
                    Text("Redacted (file name, program, host)").tag(ToolTargetPrivacy.redacted.rawValue)
                    Text("Full").tag(ToolTargetPrivacy.full.rawValue)
                }
                Text("What the hover card shows for the current tool. Never stored, never in the widget.")
                    .font(.caption).foregroundStyle(Theme.textMuted)
            }
            Section("Startup") {
                Toggle("Launch at login", isOn: launchAtLoginBinding)
            }
            Section("Updates") {
                if let reason = updater.unavailableReason {
                    Text(reason).font(.caption).foregroundStyle(Theme.textMuted)
                } else {
                    Toggle(
                        "Check for updates automatically",
                        isOn: Binding(get: { updater.automaticallyChecks }, set: { updater.automaticallyChecks = $0 }))
                    Toggle("Get beta updates", isOn: $betaUpdates)
                    Button("Check for Updates…") { updater.checkForUpdates() }
                        .disabled(!updater.canCheckForUpdates)
                    Text("Updates are signed (EdDSA) and notarized; Kaisha only contacts the update feed.")
                        .font(.caption).foregroundStyle(Theme.textMuted)
                }
            }
            Section("Time card") {
                Toggle("Check plan limits with a small Claude request", isOn: limitsCheckBinding)
                Text(
                    "For Desktop app sessions, which don't send a status line. While a session works, at most "
                        + "every 15 minutes, and when you open the menu: one Claude Haiku request of about 1,000 "
                        + "tokens in safe mode (none of your files or settings), which counts toward your plan. "
                        + "Skipped while a terminal session's status line keeps the card fresh."
                )
                .font(.caption).foregroundStyle(Theme.textMuted)
                .fixedSize(horizontal: false, vertical: true)
                if limitsCheck, let error = health.limitsCheck.lastError {
                    Label("Last check failed: \(error)", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(Theme.warningText)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Section("Alerts") {
                Toggle("Notify when a session needs you", isOn: alertBinding(AlertCenter.Keys.notifyNeedsYou))
                Toggle("Office sounds", isOn: $sound)
                Text("A chime when a session needs you; a hanko thump when a permission request is answered.")
                    .font(.caption).foregroundStyle(Theme.textMuted)
                if sound {
                    HStack {
                        Button("Play chime") { SoundPlayer.play(.chime) }
                        Button("Play hanko") { SoundPlayer.play(.hanko) }
                    }
                    .buttonStyle(.link).font(.caption)
                }
                Toggle("Notify when CI fails or changes are requested", isOn: alertBinding(AlertCenter.Keys.notifyPR))
                Toggle("Notify at 80% and 95% of plan limits", isOn: limitAlertsBinding)
                Text(
                    "Off by default — the agent CLI sends its own notifications too. Notifications wait 3 s and respect Focus modes."
                )
                .font(.caption).foregroundStyle(Theme.textMuted)
                if notifyNeedsYou || notifyPR || limitAlerts {
                    NotificationHealthRow(alerts: store.alerts)
                }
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
        .onChange(of: napMinutes) { store.applyOfficeSettings() }
        .onChange(of: waitingRoomHours) { store.applyOfficeSettings() }
        .onChange(of: waitingRoomRemoveHours) { store.applyOfficeSettings() }
        .onChange(of: privacy) { store.applyOfficeSettings() }
    }
}
