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

    init() {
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
        if needsYouChanged, Date().timeIntervalSince(lastReload) >= reloadInterval {
            lastReload = Date()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }
}
