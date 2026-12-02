import Foundation

/// Whether macOS will show Kaisha's notifications (needs you, PRs, plan limits), and what Settings
/// says when it won't. Built from what UserNotifications and the app's code signature report.
///
/// Found 2026-12-02: an unsigned build (`CODE_SIGNING_ALLOWED=NO`, e.g. `release.sh --unsigned`)
/// is signed with the identifier "Kaisha", not its bundle ID, and macOS's notification daemon
/// refuses every request from it ("Entitlement 'com.apple.private.usernotifications.bundle-identifiers'
/// required", "addRequest not allowed"). The posting code never knew, so needs-you notifications
/// silently stopped. Settings now shows this.
public enum NotificationHealth: Equatable, Sendable {
    /// macOS shows them.
    case allowed
    /// Not asked yet; asking shows macOS's permission prompt.
    case notAsked
    /// Turned off for Kaisha in System Settings → Notifications.
    case denied
    /// The code signature doesn't name the bundle ID, so macOS refuses every notification.
    case unsignedBuild
    /// macOS refused the last notification for another reason (its error text).
    case failed(String)

    /// UserNotifications' authorization status, reduced to what matters here
    /// (provisional and ephemeral count as allowed).
    public enum Authorization: Equatable, Sendable {
        case notDetermined, denied, allowed
    }

    /// What the Settings button offers to fix it.
    public enum Fix: Equatable, Sendable {
        case askPermission, openSystemSettings
    }

    public static func make(
        authorization: Authorization, signatureMatchesBundleID: Bool, lastError: String? = nil
    ) -> NotificationHealth {
        guard signatureMatchesBundleID else { return .unsignedBuild }
        switch authorization {
        case .notDetermined: return .notAsked
        case .denied: return .denied
        case .allowed: return lastError.map(NotificationHealth.failed) ?? .allowed
        }
    }

    /// One line for Settings → Alerts; nil when notifications work.
    public var problem: String? {
        switch self {
        case .allowed:
            nil
        case .notAsked:
            "macOS hasn't asked yet whether Kaisha may send notifications."
        case .denied:
            "Notifications for Kaisha are turned off in System Settings."
        case .unsignedBuild:
            "This copy of Kaisha isn't signed for its bundle ID, so macOS won't show its notifications. "
                + "Install a signed build."
        case .failed(let reason):
            "macOS refused the last notification: \(reason)"
        }
    }

    public var fix: Fix? {
        switch self {
        case .notAsked: .askPermission
        case .denied, .failed: .openSystemSettings
        case .allowed, .unsignedBuild: nil
        }
    }
}
