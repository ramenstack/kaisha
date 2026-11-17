import Foundation
import KaishaCore
import UserNotifications

/// Opt-in plan-limit notifications at 80% and 95% (FR-16), once per limit window.
/// Off by default; permission is requested only when the user turns them on.
@MainActor
final class LimitAlerts {
    static let enabledKey = "limitAlertsEnabled"

    private var thresholds: LimitThresholds
    private let stateURL: URL
    private var lastLimits: PlanLimits?

    init(appSupport: URL) {
        stateURL = appSupport.appending(path: "limit-alerts.json", directoryHint: .notDirectory)
        thresholds =
            (try? Data(contentsOf: stateURL)).flatMap { try? JSONDecoder().decode(LimitThresholds.self, from: $0) }
            ?? LimitThresholds()
    }

    static var isEnabled: Bool { UserDefaults.standard.bool(forKey: enabledKey) }

    /// Asks for notification permission (call when the user enables alerts).
    static func requestPermission() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    func evaluate(_ limits: PlanLimits?, now: Date = Date()) {
        guard let limits, limits != lastLimits else { return }
        lastLimits = limits
        let crossings = thresholds.evaluate(limits, now: now)
        if let data = try? JSONEncoder().encode(thresholds) { try? SecureFile.write(data, to: stateURL) }
        guard Self.isEnabled else { return }
        for crossing in crossings {
            let content = UNMutableNotificationContent()
            content.title = crossing.level >= 95 ? "Almost out of plan usage" : "Plan usage is getting high"
            content.body = thresholds.notificationBody(for: crossing, now: now)
            content.threadIdentifier = "limits"
            let request = UNNotificationRequest(
                identifier:
                    "limit-\(crossing.window)-\(crossing.level)-\(Int(crossing.resetsAt?.timeIntervalSince1970 ?? 0))",
                content: content, trigger: nil)
            UNUserNotificationCenter.current().add(request)
        }
    }
}
