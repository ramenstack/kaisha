import Foundation

/// Persists desk assignments to `<appSupport>/desks.json` (0600, directory 0700).
public struct DeskStore: Sendable {
    public let fileURL: URL

    public init(appSupport: URL) {
        self.fileURL = appSupport.appending(path: "desks.json", directoryHint: .notDirectory)
    }

    public func load() -> [String: DeskRecord] {
        guard let data = try? Data(contentsOf: fileURL) else { return [:] }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return (try? decoder.decode([String: DeskRecord].self, from: data)) ?? [:]
    }

    public func save(_ records: [String: DeskRecord]) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        guard let data = try? encoder.encode(records) else { return }
        do {
            try SecureFile.write(data, to: fileURL)
        } catch {
            Log.state.error("Failed to save desks: \(String(describing: error), privacy: .public)")
        }
    }
}

/// Atomic writes with owner-only permissions (PRD §11: files 0600, directories 0700).
public enum SecureFile {
    public static func write(_ data: Data, to url: URL) throws {
        let directory = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(
            at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        try data.write(to: url, options: [.atomic])
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    }
}
