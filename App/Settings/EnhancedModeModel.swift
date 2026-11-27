import Foundation
import KaishaCore
import Observation

/// Drives the Enhanced Mode screen. File work runs off the main actor.
@MainActor
@Observable
final class EnhancedModeModel {
    enum Phase: Equatable {
        case off
        case on
        case partial
        case problem(String)
    }

    private(set) var phase: Phase = .off
    private(set) var preview: EnhancedModeInstaller.Preview?
    private(set) var lastBackup: String?
    private(set) var busy = false
    private(set) var message: String?

    private let installer: EnhancedModeInstaller
    private let onChange: @MainActor () -> Void

    init(paths: Paths, bundle: Bundle = .main, onChange: @escaping @MainActor () -> Void = {}) {
        installer = EnhancedModeInstaller(locations: .init(paths: paths, bundle: bundle))
        self.onChange = onChange
    }

    var settingsPath: String { installer.locations.settings.path }

    func refresh() {
        let installer = self.installer
        Task {
            let (status, preview) = await Task.detached {
                (installer.status(), Result { try installer.previewInstall() })
            }.value
            apply(status)
            switch preview {
            case .success(let preview):
                self.preview = phase == .on ? nil : preview
            case .failure(let error):
                // Say why Enable is unavailable instead of leaving a silently disabled button.
                self.preview = nil
                if phase == .off { phase = .problem(Self.explain(error)) }
                Log.installer.error("Enhanced Mode preview failed: \(String(describing: error), privacy: .private)")
            }
        }
    }

    func enable() {
        run { installer in
            let state = try installer.install()
            return "Enhanced Mode is on. Restart running sessions so they pick up the hooks."
                + (state.lastBackup.map { " Backup: \($0)" } ?? "")
        }
    }

    func disable() {
        run { installer in
            let backup = try installer.uninstall()
            return "Enhanced Mode is off; your original status line is restored."
                + (backup.map { " Backup: \($0.path)" } ?? "")
        }
    }

    private func run(_ action: @escaping @Sendable (EnhancedModeInstaller) throws -> String) {
        guard !busy else { return }
        busy = true
        message = nil
        let installer = self.installer
        Task {
            let result = await Task.detached { () -> Result<String, Error> in
                Result { try action(installer) }
            }.value
            busy = false
            switch result {
            case .success(let text): message = text
            case .failure(let error):
                message = Self.explain(error)
                Log.installer.error("Enhanced Mode change failed: \(String(describing: error), privacy: .private)")
            }
            refresh()
            onChange()
        }
    }

    private func apply(_ status: EnhancedModeInstaller.Status) {
        lastBackup = status.state?.lastBackup
        if let error = status.inspectionError {
            phase = .problem(Self.explain(error))
        } else if status.inspection?.isFullyInstalled == true {
            phase = .on
        } else if status.inspection?.isInstalled == true {
            phase = .partial
        } else {
            phase = .off
        }
    }

    static func explain(_ error: Error) -> String {
        switch error as? EnhancedModeInstaller.InstallError {
        case .symlinkOutsideHome: "settings.json is a link to a file outside your home folder, so Kaisha won't edit it."
        case .notARegularFile: "settings.json isn't a regular file, so Kaisha won't edit it."
        case .managedPolicyBlocksHooks: "A managed policy on this Mac only allows administrator hooks."
        case .merge(.invalidJSON):
            "settings.json isn't strict JSON (comments or trailing commas?). Fix it and try again."
        case .merge(.unsupportedStatusLine): "Your status line isn't a command, so Kaisha can't wrap it."
        case .merge: "settings.json has an unexpected shape, so Kaisha left it alone."
        case .missingBinaries: "This copy of Kaisha is missing its bridge. Reinstall Kaisha."
        case .validationFailed: "The change didn't validate, so your original settings were restored."
        case .io: "Couldn't write the change. Nothing was left half-done; details are in Kaisha's log."
        case nil: "Something went wrong, and your settings weren't changed. Details are in Kaisha's log."
        }
    }
}
