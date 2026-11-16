import CryptoKit
import Foundation

/// A Claude Code configuration directory (`~/.claude` or a `CLAUDE_CONFIG_DIR`).
/// Every session and usage record is scoped by `id` (the local equivalent of tenant scoping, PRD §11).
public struct ClaudeRoot: Sendable, Hashable, Codable, Identifiable {
    public static let defaultId = "default"

    public let id: String
    public let path: URL
    public var label: String

    public init(id: String, path: URL, label: String) {
        self.id = id
        self.path = path
        self.label = label
    }

    /// Builds a root with a stable id: `default` for the standard root, otherwise a short path hash.
    public static func make(path: URL, isDefault: Bool, label: String? = nil) -> ClaudeRoot {
        let standardized = path.standardizedFileURL
        let id: String
        if isDefault {
            id = defaultId
        } else {
            let digest = SHA256.hash(data: Data(standardized.path.utf8))
            id = "root-" + digest.prefix(6).map { String(format: "%02x", $0) }.joined()
        }
        return ClaudeRoot(
            id: id, path: standardized, label: label ?? (isDefault ? "Default" : standardized.lastPathComponent))
    }

    public var sessionsDirectory: URL { path.appending(path: "sessions", directoryHint: .isDirectory) }
    public var projectsDirectory: URL { path.appending(path: "projects", directoryHint: .isDirectory) }
}
