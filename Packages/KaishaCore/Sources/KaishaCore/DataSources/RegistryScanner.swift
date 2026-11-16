import Foundation

/// The result of scanning one root's `sessions/` directory.
public struct RegistryScan: Sendable, Equatable {
    public let rootId: String
    /// Whether the Claude root directory itself exists (drives the "Claude Code not found" hint).
    public let rootExists: Bool
    /// Live entries only, sorted by start time (oldest first).
    public let entries: [RegistryEntry]

    public init(rootId: String, rootExists: Bool, entries: [RegistryEntry]) {
        self.rootId = rootId
        self.rootExists = rootExists
        self.entries = entries
    }
}

/// Reads `<root>/sessions/*.json` and keeps entries whose process is still alive.
/// Never opens the `*.key` files that live in the same directory.
public struct RegistryScanner: Sendable {
    /// Registry files are tiny; anything larger is ignored as malformed.
    public static let maxFileBytes = 64 * 1024

    private let liveness: any ProcessLivenessChecking

    public init(liveness: any ProcessLivenessChecking = DarwinProcessLiveness()) {
        self.liveness = liveness
    }

    public func scan(_ root: ClaudeRoot) -> RegistryScan {
        let fileManager = FileManager.default
        var isDirectory: ObjCBool = false
        let rootExists =
            fileManager.fileExists(atPath: root.path.path, isDirectory: &isDirectory) && isDirectory.boolValue
        guard rootExists,
            let names = try? fileManager.contentsOfDirectory(atPath: root.sessionsDirectory.path)
        else {
            return RegistryScan(rootId: root.id, rootExists: rootExists, entries: [])
        }

        var entries: [RegistryEntry] = []
        for name in names where name.hasSuffix(".json") && !name.hasPrefix(".") {
            let url = root.sessionsDirectory.appending(path: name, directoryHint: .notDirectory)
            guard let data = Self.readSmallFile(url),
                let entry = RegistryEntry(data: data),
                liveness.isAlive(pid: entry.pid, procStart: entry.procStart)
            else { continue }
            entries.append(entry)
        }

        // Two files can briefly describe the same session (e.g. during a restart); keep the newest.
        var bySession: [String: RegistryEntry] = [:]
        for entry in entries {
            if let existing = bySession[entry.sessionId],
                (existing.statusUpdatedAt ?? .distantPast) >= (entry.statusUpdatedAt ?? .distantPast)
            {
                continue
            }
            bySession[entry.sessionId] = entry
        }
        let sorted = bySession.values.sorted {
            ($0.startedAt ?? .distantPast, $0.sessionId) < ($1.startedAt ?? .distantPast, $1.sessionId)
        }
        return RegistryScan(rootId: root.id, rootExists: true, entries: sorted)
    }

    static func readSmallFile(_ url: URL) -> Data? {
        guard let handle = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? handle.close() }
        guard let data = try? handle.read(upToCount: maxFileBytes + 1), data.count <= maxFileBytes else { return nil }
        return data
    }
}
