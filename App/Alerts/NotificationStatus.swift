import Foundation
import KaishaCore
import Security
import UserNotifications

/// What Settings → Alerts shows about notification delivery: macOS's permission for Kaisha, whether
/// this copy's code signature names its bundle ID (unsigned builds are refused), and the last error
/// macOS returned for a notification.
@MainActor
@Observable
final class NotificationStatus {
    private(set) var health: NotificationHealth?
    @ObservationIgnored private var lastError: String?
    @ObservationIgnored private let signatureMatchesBundleID = NotificationStatus.signatureNamesBundleID()

    /// Reads macOS's current permission for Kaisha and recomputes `health`.
    func refresh() {
        // The handler runs on a background queue: @Sendable, so it doesn't inherit the main actor.
        UNUserNotificationCenter.current().getNotificationSettings { @Sendable settings in
            let authorization: NotificationHealth.Authorization =
                switch settings.authorizationStatus {
                case .notDetermined: .notDetermined
                case .denied: .denied
                default: .allowed
                }
            Task { @MainActor in self.update(authorization) }
        }
    }

    /// Records how the last notification went (nil = delivered to macOS) and refreshes.
    func recordDelivery(error: String?) {
        lastError = error
        refresh()
    }

    private func update(_ authorization: NotificationHealth.Authorization) {
        let next = NotificationHealth.make(
            authorization: authorization, signatureMatchesBundleID: signatureMatchesBundleID, lastError: lastError)
        if next != health {
            Log.ui.notice("Notifications: \(String(describing: next), privacy: .public)")
        }
        health = next
    }

    /// True when this process is signed with its bundle ID as the signing identifier, which macOS's
    /// notification daemon needs. Unsigned builds carry the linker's identifier ("Kaisha") instead.
    nonisolated private static func signatureNamesBundleID() -> Bool {
        guard let bundleID = Bundle.main.bundleIdentifier else { return false }
        var code: SecCode?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code else { return false }
        var staticCode: SecStaticCode?
        guard SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode else { return false }
        var info: CFDictionary?
        guard
            SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
                == errSecSuccess,
            let info = info as? [String: Any]
        else { return false }
        return info[kSecCodeInfoIdentifier as String] as? String == bundleID
    }
}
