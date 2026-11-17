import Foundation

/// Finds the `claude` executable. Apps launched from Finder get a minimal `PATH`,
/// so common install locations are checked too. No shell is involved.
public struct ClaudeCLILocator: Sendable {
    public init() {}

    public func locate(environment: [String: String], home: URL) -> URL? {
        locate(executable: "claude", environment: environment, home: home)
    }

    /// Any CLI by name (e.g. `gh`), using the same PATH + common-location search.
    public func locate(executable name: String, environment: [String: String], home: URL) -> URL? {
        let fileManager = FileManager.default
        for directory in candidateDirectories(environment: environment, home: home) {
            let candidate = URL(fileURLWithPath: directory, isDirectory: true).appending(path: name)
            if fileManager.isExecutableFile(atPath: candidate.path) {
                return candidate
            }
        }
        return nil
    }

    func candidateDirectories(environment: [String: String], home: URL) -> [String] {
        let fromPath = (environment["PATH"] ?? "").split(separator: ":").map(String.init)
        let common = [
            home.appending(path: ".local/bin").path,
            "/opt/homebrew/bin",
            "/usr/local/bin",
            home.appending(path: ".claude/local").path,
            home.appending(path: ".npm-global/bin").path,
            home.appending(path: ".bun/bin").path,
        ]
        var seen = Set<String>()
        return (fromPath + common).filter { !$0.isEmpty && seen.insert($0).inserted }
    }
}
