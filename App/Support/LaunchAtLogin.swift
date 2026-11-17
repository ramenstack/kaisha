import KaishaCore
import ServiceManagement

/// "Open Kaisha when you log in" (FR-28), via `SMAppService`.
@MainActor
enum LaunchAtLogin {
    static var isEnabled: Bool { SMAppService.mainApp.status == .enabled }

    /// Registers or unregisters the app; returns the resulting state.
    @discardableResult
    static func set(_ enabled: Bool) -> Bool {
        do {
            if enabled { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            Log.ui.error("Launch at login change failed: \(String(describing: error), privacy: .public)")
        }
        return isEnabled
    }
}
