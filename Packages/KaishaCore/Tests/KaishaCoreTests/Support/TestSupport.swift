import Foundation

@testable import KaishaCore

/// Files checked into the repository (art spec, palette, sprite maps), located from this source file.
enum Repo {
    static func url(_ relativePath: String) -> URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: relativePath)
    }
}

enum Fixture {
    static func url(_ relativePath: String) throws -> URL {
        guard let base = Bundle.module.resourceURL?.appending(path: "Fixtures") else {
            throw FixtureError.missingBundle
        }
        let url = base.appending(path: relativePath)
        guard FileManager.default.fileExists(atPath: url.path) else { throw FixtureError.missing(relativePath) }
        return url
    }

    static func data(_ relativePath: String) throws -> Data {
        try Data(contentsOf: url(relativePath))
    }

    static func registryFiles() throws -> [URL] {
        let directory = try url("registry")
        return try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" }
            .sorted { $0.lastPathComponent < $1.lastPathComponent }
    }

    enum FixtureError: Error { case missingBundle, missing(String) }
}

/// A temp directory that deletes itself; stands in for `~/.claude` / `KAISHA_HOME` in tests.
final class TempDirectory {
    let url: URL

    init() throws {
        url = FileManager.default.temporaryDirectory.appending(path: "kaisha-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    }

    deinit { try? FileManager.default.removeItem(at: url) }

    func write(_ data: Data, to relativePath: String) throws {
        let target = url.appending(path: relativePath)
        try FileManager.default.createDirectory(
            at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
        try data.write(to: target)
    }
}

/// Liveness stub: only the listed PIDs are alive.
struct FakeLiveness: ProcessLivenessChecking {
    var alive: Set<Int32>
    func isAlive(pid: Int32, procStart: String?) -> Bool { alive.contains(pid) }
}

extension Date {
    static let t0 = Date(timeIntervalSince1970: 1_794_850_000)
    func plus(_ seconds: TimeInterval) -> Date { addingTimeInterval(seconds) }
}

/// Builds registry JSON for tests.
func registryJSON(
    pid: Int, sessionId: String, status: String = "busy", name: String = "Test", cwd: String = "/tmp/project",
    entrypoint: String = "cli", startedAt: Int = 1_794_850_000_000, statusUpdatedAt: Date? = nil
) -> Data {
    var object: [String: Any] = [
        "pid": pid, "sessionId": sessionId, "status": status, "name": name, "cwd": cwd,
        "entrypoint": entrypoint, "startedAt": startedAt, "kind": "interactive",
    ]
    if let statusUpdatedAt { object["statusUpdatedAt"] = Int(statusUpdatedAt.timeIntervalSince1970 * 1000) }
    return (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
}

func registryEntry(
    pid: Int32 = 100, sessionId: String = "11111111-1111-4111-8111-111111111111", status: String = "busy",
    name: String = "Test", startedAt: Int = 1_794_850_000_000, statusUpdatedAt: Date? = nil
) -> RegistryEntry {
    // swiftlint:disable:next force_unwrapping
    RegistryEntry(
        data: registryJSON(
            pid: Int(pid), sessionId: sessionId, status: status, name: name, startedAt: startedAt,
            statusUpdatedAt: statusUpdatedAt))!
}

func agentsSnapshot(_ entries: [[String: Any]], rootId: String = ClaudeRoot.defaultId, at: Date) -> AgentsSnapshot {
    let data = (try? JSONSerialization.data(withJSONObject: entries)) ?? Data()
    // swiftlint:disable:next force_unwrapping
    return AgentsSnapshot.parse(data, rootId: rootId, capturedAt: at)!
}
