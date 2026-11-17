import Foundation

/// Timestamped copies of `settings.json` taken before every Enhanced Mode write (FR-7):
/// `<appSupport>/backups/settings.<UTC timestamp>.json`, `0600`, newest `keep` retained.
public struct BackupStore: Sendable {
    public let directory: URL
    public let keep: Int

    public init(appSupport: URL, keep: Int = 20) {
        directory = appSupport.appending(path: "backups", directoryHint: .isDirectory)
        self.keep = max(1, keep)
    }

    /// Saves a copy and returns its URL.
    public func save(_ data: Data, now: Date = Date()) throws -> URL {
        let stamp = now.formatted(
            Date.ISO8601FormatStyle(timeZone: .gmt).year().month().day().dateSeparator(.omitted)
                .time(includingFractionalSeconds: true).timeSeparator(.omitted))
        var url = directory.appending(path: "settings.\(stamp).json", directoryHint: .notDirectory)
        var suffix = 1
        while FileManager.default.fileExists(atPath: url.path) {
            url = directory.appending(path: "settings.\(stamp)-\(suffix).json", directoryHint: .notDirectory)
            suffix += 1
        }
        try SecureFile.write(data, to: url)
        prune()
        return url
    }

    /// Backups, newest first.
    public func list() -> [URL] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.lastPathComponent.hasPrefix("settings.") && $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent > $1.lastPathComponent }
    }

    private func prune() {
        for old in list().dropFirst(keep) { try? FileManager.default.removeItem(at: old) }
    }
}
