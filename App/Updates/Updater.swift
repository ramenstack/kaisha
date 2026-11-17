import AppKit
import KaishaCore
import Sparkle

/// Auto-updates through Sparkle 2 (PRD §8, TB6): an EdDSA-signed appcast over HTTPS, with a
/// beta channel the user can opt into. Updates are off unless the build carries both a feed URL
/// (`SUFeedURL`) and an EdDSA public key (`SUPublicEDKey`) — `scripts/release.sh` compiles them
/// in — and never run in isolated dev/test runs (`KAISHA_HOME` set).
@MainActor
@Observable
final class Updater: NSObject, SPUUpdaterDelegate {
    static let shared = Updater()
    nonisolated static let betaKey = "updates.beta"

    /// Why updates are off, for Settings (nil when they're on).
    let unavailableReason: String?
    private(set) var canCheckForUpdates = false
    @ObservationIgnored private var controller: SPUStandardUpdaterController?
    @ObservationIgnored private var observation: NSKeyValueObservation?

    override init() {
        let info = Bundle.main.infoDictionary ?? [:]
        let feed = (info["SUFeedURL"] as? String).flatMap(URL.init(string:))
        let key = (info["SUPublicEDKey"] as? String) ?? ""
        let environment = ProcessInfo.processInfo.environment
        let isolated = ["KAISHA_HOME", "KAISHA_CLAUDE_ROOT"].contains { !(environment[$0] ?? "").isEmpty }
        if isolated {
            unavailableReason = "Updates are off in isolated runs (KAISHA_HOME or KAISHA_CLAUDE_ROOT is set)."
        } else if feed?.scheme != "https" || key.isEmpty {
            unavailableReason = "This build has no update feed (development build)."
        } else {
            unavailableReason = nil
        }
        super.init()
    }

    var isAvailable: Bool { unavailableReason == nil }

    /// Starts Sparkle's scheduler. Sparkle asks the user before its first automatic check.
    func start() {
        guard isAvailable, controller == nil else { return }
        let controller = SPUStandardUpdaterController(
            startingUpdater: true, updaterDelegate: self, userDriverDelegate: nil)
        self.controller = controller
        let publish: @Sendable (SPUUpdater, NSKeyValueObservedChange<Bool>) -> Void = { [weak self] _, change in
            let canCheck = change.newValue ?? false
            Task { @MainActor in self?.canCheckForUpdates = canCheck }
        }
        observation = controller.updater.observe(
            \.canCheckForUpdates, options: [.initial, .new], changeHandler: publish)
    }

    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    var automaticallyChecks: Bool {
        get { controller?.updater.automaticallyChecksForUpdates ?? false }
        set { controller?.updater.automaticallyChecksForUpdates = newValue }
    }

    // MARK: SPUUpdaterDelegate

    /// Stable users get untagged items; beta testers also get items in the `beta` channel.
    nonisolated func allowedChannels(for updater: SPUUpdater) -> Set<String> {
        UserDefaults.standard.bool(forKey: Self.betaKey) ? ["beta"] : []
    }
}
