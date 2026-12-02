import AppKit
import KaishaCore
import SwiftUI

/// Settings → Alerts, under the notification toggles: says when macOS won't show Kaisha's
/// notifications and offers the fix, plus a test notification.
struct NotificationHealthRow: View {
    let alerts: AlertCenter

    var body: some View {
        let health = alerts.status.health
        VStack(alignment: .leading, spacing: 6) {
            if let problem = health?.problem {
                Label(problem, systemImage: "exclamationmark.triangle")
                    .foregroundStyle(Theme.warningText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: 12) {
                switch health?.fix {
                case .askPermission:
                    Button("Allow Notifications…") { alerts.requestPermission() }
                case .openSystemSettings:
                    Button("Open Notification Settings…") { Self.openNotificationSettings() }
                case nil:
                    EmptyView()
                }
                Button("Send a Test Notification") { alerts.sendTest() }
            }
            .buttonStyle(.link)
        }
        .font(.caption)
        .task { alerts.status.refresh() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            alerts.status.refresh()  // back from System Settings
        }
    }

    private static func openNotificationSettings() {
        let id = Bundle.main.bundleIdentifier ?? "com.ianmapa.kaisha"
        if let url = URL(string: "x-apple.systempreferences:com.apple.Notifications-Settings.extension?id=\(id)") {
            NSWorkspace.shared.open(url)
        }
    }
}
