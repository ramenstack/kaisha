import AppKit
import KaishaCore

/// Office simulator (FR-30): replays `Simulator/*.json` (bundled) instead of live sessions.
/// Debug builds start one from `KAISHA_SIMULATOR_TIMELINE=<path>`; the menu offers the bundled
/// timelines in Debug builds, or in any build while ⌥ is held.
@MainActor
enum SimulatorController {
    static var bundledTimelines: [String] {
        (Bundle.main.urls(forResourcesWithExtension: "json", subdirectory: "Simulator") ?? [])
            .map { $0.deletingPathExtension().lastPathComponent }
            .sorted()
    }

    static var isAvailable: Bool {
        #if DEBUG
            return true
        #else
            return NSEvent.modifierFlags.contains(.option)
        #endif
    }

    static func start(_ name: String, store: Store) {
        guard let url = Bundle.main.url(forResource: name, withExtension: "json", subdirectory: "Simulator") else {
            return
        }
        start(url: url, store: store)
    }

    static func start(url: URL, store: Store) {
        do {
            store.startSimulation(try SimulatorTimeline.parse(try Data(contentsOf: url)))
        } catch {
            Log.ui.error("Simulator timeline invalid: \(String(describing: error), privacy: .public)")
        }
    }

    /// Debug: `KAISHA_SIMULATOR_TIMELINE=/path/timeline.json` replays at launch (the /simulate command).
    static func startFromEnvironment(store: Store) -> Bool {
        #if DEBUG
            guard let path = ProcessInfo.processInfo.environment["KAISHA_SIMULATOR_TIMELINE"], !path.isEmpty else {
                return false
            }
            start(url: URL(fileURLWithPath: path), store: store)
            return true
        #else
            return false
        #endif
    }
}
