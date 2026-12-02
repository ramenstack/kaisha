import AppKit
import KaishaCore
import UserNotifications

/// Alerts when a session needs you (FR-25) or its PR needs attention (FR-26).
/// The desk lamp, bubble and menu bar badge update immediately (scene + badge); notifications
/// and sound are opt-in (off by default, to avoid doubling the agent CLI's own notifications).
/// Whether macOS actually delivers them is tracked in `status`, shown in Settings → Alerts.
@MainActor
final class AlertCenter: NSObject, UNUserNotificationCenterDelegate {
    enum Keys {
        static let notifyNeedsYou = "alerts.notifyNeedsYou"
        static let sound = "alerts.sound"
        static let notifyPR = "alerts.notifyPR"
    }

    static let debounce: Duration = .seconds(3)
    private nonisolated static let category = "NEEDS_YOU"
    private nonisolated static let focusAction = "FOCUS"

    /// Focus a session by id (wired to the office's focuser).
    var onFocus: ((String) -> Void)?
    /// Whether macOS delivers Kaisha's notifications (Settings → Alerts).
    let status = NotificationStatus()

    private var needsYou: Set<String>?
    private var pending: [String: Task<Void, Never>] = [:]
    private var prAlerted: Set<String> = []
    private var latest: OfficeSnapshot = .empty
    private var sounds = OfficeSounds()

    func register() {
        let center = UNUserNotificationCenter.current()
        center.delegate = self
        let focus = UNNotificationAction(identifier: Self.focusAction, title: "Focus", options: [.foreground])
        center.setNotificationCategories([
            UNNotificationCategory(identifier: Self.category, actions: [focus], intentIdentifiers: [])
        ])
        // Permission belongs to this copy of the app: a new build or install location has to ask
        // again, even though the settings are already on. macOS prompts only if it hasn't asked yet.
        if Self.anyNotificationsOn { requestPermission() } else { status.refresh() }
    }

    /// Any of the needs-you, PR or plan-limit notifications is on.
    static var anyNotificationsOn: Bool {
        let defaults = UserDefaults.standard
        return defaults.bool(forKey: Keys.notifyNeedsYou) || defaults.bool(forKey: Keys.notifyPR)
            || LimitAlerts.isEnabled
    }

    /// Asks macOS for permission (its prompt appears only the first time), then refreshes `status`.
    func requestPermission() {
        // The handler runs on a background queue: @Sendable, so it doesn't inherit the main actor.
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { @Sendable _, error in
            let message = error?.localizedDescription
            Task { @MainActor in
                if let message { Log.ui.error("Notification permission: \(message, privacy: .public)") }
                self.status.refresh()
            }
        }
    }

    /// Settings → Alerts: what a needs-you notification looks like, and whether macOS delivers it.
    func sendTest() {
        post(
            id: "test-\(UUID().uuidString)", title: "A session needs you",
            body: "Test from Kaisha: a session waiting on a permission prompt or a question looks like this.",
            sessionId: "", focusable: false)
    }

    func process(_ snapshot: OfficeSnapshot) {
        latest = snapshot
        let sessions = snapshot.allSessions
        let cues = sounds.cues(for: sessions, at: Date())
        if UserDefaults.standard.bool(forKey: Keys.sound) { cues.forEach(SoundPlayer.play) }
        let current = Set(sessions.filter { $0.activity.needsYou }.map(\.id))
        guard let previous = needsYou else {
            // First snapshot after launch: what's already waiting isn't news.
            needsYou = current
            prAlerted = Set(sessions.compactMap(Self.prKey))
            return
        }
        needsYou = current

        for id in current.subtracting(previous) {
            guard UserDefaults.standard.bool(forKey: Keys.notifyNeedsYou) else { continue }
            pending[id] = Task { [weak self] in
                try? await Task.sleep(for: Self.debounce)
                guard !Task.isCancelled else { return }
                self?.notifyNeedsYou(id)
            }
        }
        for id in previous.subtracting(current) {
            pending.removeValue(forKey: id)?.cancel()
            UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: ["needs-\(id)"])
        }

        for session in sessions {
            guard let key = Self.prKey(session), !prAlerted.contains(key), let pr = session.pr else { continue }
            prAlerted.insert(key)
            guard UserDefaults.standard.bool(forKey: Keys.notifyPR) else { continue }
            let what = pr.ci == .failing ? "CI is failing" : "changes were requested"
            post(
                id: "pr-\(key)", title: "PR #\(pr.number): \(what)", body: "\(session.name) · \(pr.title)",
                sessionId: session.id)
        }
    }

    /// Identifies an attention-worthy PR state, so each one alerts once.
    private static func prKey(_ session: SessionState) -> String? {
        guard let pr = session.pr, pr.needsAttention else { return nil }
        return "\(session.id)#\(pr.number)#\(pr.ci.rawValue)#\(pr.review.rawValue)"
    }

    private func notifyNeedsYou(_ id: String) {
        pending[id] = nil
        guard let session = latest.allSessions.first(where: { $0.id == id }), session.activity.needsYou else { return }
        post(id: "needs-\(id)", title: "\(session.name) needs you", body: session.activity.label, sessionId: id)
    }

    private func post(id: String, title: String, body: String, sessionId: String, focusable: Bool = true) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if focusable { content.categoryIdentifier = Self.category }
        content.userInfo = ["sessionId": sessionId]
        content.threadIdentifier = "sessions"
        let request = UNNotificationRequest(identifier: id, content: content, trigger: nil)
        // macOS may refuse it (no permission, an unsigned build): record that for Settings, don't drop it.
        UNUserNotificationCenter.current().add(request) { @Sendable error in
            let message = error?.localizedDescription
            Task { @MainActor in
                if let message { Log.ui.error("Notification refused: \(message, privacy: .public)") }
                self.status.recordDelivery(error: message)
            }
        }
    }

    // MARK: UNUserNotificationCenterDelegate

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse
    ) async {
        guard let id = response.notification.request.content.userInfo["sessionId"] as? String,
            Validate.isSessionId(id),
            [Self.focusAction, UNNotificationDefaultActionIdentifier].contains(response.actionIdentifier)
        else { return }
        await MainActor.run { self.onFocus?(id) }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .sound]
    }
}
