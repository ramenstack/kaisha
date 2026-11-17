import Foundation
import KaishaCore
import WidgetKit

/// Writes the minimal widget snapshot into the App Group container and asks WidgetKit to
/// reload (throttled, since WidgetKit budgets reloads). PRD FR-27; Spike S5.
@MainActor
final class WidgetSnapshotWriter {
    private let fileURL: URL?
    private var lastWritten: WidgetSnapshot?
    private var lastReload: Date = .distantPast
    private let reloadInterval: TimeInterval = 60
    private let reloadsWidget: Bool
    private var pendingWrite: Task<Void, Never>?
    private var latest: OfficeSnapshot?
    /// Coalesce bursts of changes (FR-27: debounced 2 s).
    private let debounce: Duration = .seconds(2)

    init(environment: [String: String] = ProcessInfo.processInfo.environment) {
        // Isolated dev/test runs (KAISHA_HOME set) must never overwrite the real widget's data.
        if let isolated = environment["KAISHA_HOME"], !isolated.isEmpty {
            fileURL = URL(fileURLWithPath: isolated).appending(path: "AppSupport/\(WidgetSnapshot.fileName)")
            reloadsWidget = false
            return
        }
        reloadsWidget = true
        let group = Bundle.main.object(forInfoDictionaryKey: "KaishaAppGroup") as? String
        let container = group.flatMap {
            FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: $0)
        }
        fileURL = container?.appending(path: WidgetSnapshot.fileName)
        if let fileURL {
            Log.widget.info("Widget snapshot path: \(fileURL.path, privacy: .private)")
        } else {
            Log.widget.error("App Group container unavailable; widget will show placeholder")
        }
    }

    func write(_ office: OfficeSnapshot) {
        latest = office
        guard pendingWrite == nil else { return }
        pendingWrite = Task { [weak self] in
            try? await Task.sleep(for: self?.debounce ?? .seconds(2))
            guard let self, let office = self.latest else { return }
            self.pendingWrite = nil
            self.writeNow(office)
        }
    }

    private func writeNow(_ office: OfficeSnapshot) {
        guard let fileURL else { return }
        let snapshot = WidgetSnapshot(office: office)
        var comparable = snapshot
        comparable.generatedAt = lastWritten?.generatedAt ?? snapshot.generatedAt
        guard comparable != lastWritten else { return }

        do {
            try SecureFile.write(try snapshot.encoded(), to: fileURL)
        } catch {
            Log.widget.error("Writing widget snapshot failed: \(String(describing: error), privacy: .public)")
            return
        }
        let needsYouChanged = snapshot.needsYou != lastWritten?.needsYou
        lastWritten = snapshot
        if reloadsWidget, needsYouChanged, Date().timeIntervalSince(lastReload) >= reloadInterval {
            lastReload = Date()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
