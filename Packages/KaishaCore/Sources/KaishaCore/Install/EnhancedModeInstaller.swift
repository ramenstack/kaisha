import Darwin
import Foundation

/// Enables and disables Enhanced Mode (FR-6 – FR-8, PRD §13.1 Flow B):
/// back up → merge owned entries only → atomic write → re-parse validation → auto-restore.
/// Refuses symlinks that leave `$HOME`, non-regular files, invalid JSON and managed policies
/// that block user hooks. Used by the app's Settings and by `kaisha-bridge uninstall`.
public struct EnhancedModeInstaller: Sendable {
    public struct Locations: Sendable {
        public var settings: URL
        public var homeDirectory: URL
        public var kaishaHome: URL
        public var appSupport: URL
        /// Inside the app bundle (nil for the CLI's uninstall, which needs none).
        public var bridgeSource: URL?
        public var wrapperSource: URL?
        public var managedSettings: URL

        public init(
            settings: URL, homeDirectory: URL, kaishaHome: URL, appSupport: URL, bridgeSource: URL? = nil,
            wrapperSource: URL? = nil,
            managedSettings: URL = URL(fileURLWithPath: "/Library/Application Support/ClaudeCode/managed-settings.json")
        ) {
            self.settings = settings
            self.homeDirectory = homeDirectory
            self.kaishaHome = kaishaHome
            self.appSupport = appSupport
            self.bridgeSource = bridgeSource
            self.wrapperSource = wrapperSource
            self.managedSettings = managedSettings
        }

        /// Default locations for a Claude root (the first root holds the user's settings).
        public init(paths: Paths, bundle: Bundle? = nil) {
            let root = paths.claudeRoots.first?.path ?? paths.homeDirectory.appending(path: ".claude")
            self.init(
                settings: root.appending(path: "settings.json", directoryHint: .notDirectory),
                homeDirectory: paths.homeDirectory, kaishaHome: paths.kaishaHome, appSupport: paths.appSupport,
                bridgeSource: bundle?.bundleURL.appending(path: "Contents/Helpers/kaisha-bridge"),
                wrapperSource: bundle?.url(forResource: "kaisha-statusline", withExtension: "sh"))
        }
    }

    public enum InstallError: Error, Equatable {
        case symlinkOutsideHome
        case notARegularFile
        case managedPolicyBlocksHooks
        case merge(SettingsMerger.MergeError)
        case missingBinaries
        case io(String)
        /// The written file failed validation and the original was put back.
        case validationFailed
    }

    /// What Kaisha remembers about an install (`enhanced-mode.json`, `0600`).
    public struct State: Codable, Sendable, Equatable {
        public var installedAt: Date
        /// The user's own `statusLine` object, rendered as JSON (nil if there was none).
        public var originalStatusLine: String?
        public var lastBackup: String?
    }

    public struct Preview: Sendable, Equatable {
        public var before: String
        public var after: String
        public var diff: [DiffLine]
    }

    public struct Status: Sendable, Equatable {
        public var inspection: SettingsMerger.Inspection?
        public var inspectionError: InstallError?
        public var state: State?
        public var binariesInstalled: Bool
    }

    public let locations: Locations
    /// Test seam: how the merged settings are written (default: atomic rename).
    let write: @Sendable (Data, URL) throws -> Void

    public init(locations: Locations) {
        self.init(locations: locations, write: Self.atomicWrite)
    }

    init(locations: Locations, write: @escaping @Sendable (Data, URL) throws -> Void) {
        self.locations = locations
        self.write = write
    }

    var stateURL: URL { locations.appSupport.appending(path: "enhanced-mode.json", directoryHint: .notDirectory) }
    var binDirectory: URL { locations.kaishaHome.appending(path: "bin", directoryHint: .isDirectory) }
    var originalCommandURL: URL {
        locations.kaishaHome.appending(path: "original-statusline", directoryHint: .notDirectory)
    }
    var backups: BackupStore { BackupStore(appSupport: locations.appSupport) }

    // MARK: Status & preview

    public func status() -> Status {
        var status = Status(
            inspection: nil, inspectionError: nil, state: loadState(),
            binariesInstalled: FileManager.default.isExecutableFile(
                atPath: binDirectory.appending(path: "kaisha-bridge").path))
        do {
            let target = try resolveSettings()
            status.inspection = try SettingsMerger.inspect(try? Data(contentsOf: target))
        } catch let error as InstallError {
            status.inspectionError = error
        } catch let error as SettingsMerger.MergeError {
            status.inspectionError = .merge(error)
        } catch {
            status.inspectionError = .io(String(describing: error))
        }
        return status
    }

    /// The exact change Enable would make (FR-6).
    public func previewInstall() throws -> Preview {
        let target = try resolveSettings()
        let before = (try? Data(contentsOf: target)) ?? Data()
        let after = try merge { try SettingsMerger.install(before, previousOriginal: loadOriginal()).settings }
        let beforeText = String(bytes: before, encoding: .utf8) ?? ""
        let afterText = String(bytes: after, encoding: .utf8) ?? ""
        return Preview(before: beforeText, after: afterText, diff: LineDiff.diff(beforeText, afterText))
    }

    // MARK: Install

    @discardableResult
    public func install(now: Date = Date()) throws -> State {
        try checkManagedPolicy()
        guard let bridge = locations.bridgeSource, let wrapper = locations.wrapperSource,
            FileManager.default.fileExists(atPath: bridge.path), FileManager.default.fileExists(atPath: wrapper.path)
        else { throw InstallError.missingBinaries }
        let target = try resolveSettings()
        let original = try? Data(contentsOf: target)
        let result = try merge { try SettingsMerger.install(original, previousOriginal: loadOriginal()) }

        try io {
            try installExecutable(bridge, as: "kaisha-bridge")
            try installExecutable(wrapper, as: "kaisha-statusline.sh")
            if let command = result.originalStatusLineCommand {
                try SecureFile.write(Data(command.utf8), to: originalCommandURL)
            } else {
                try? FileManager.default.removeItem(at: originalCommandURL)
            }
        }
        let backup = try original.map { data in try io { try backups.save(data, now: now) } }
        try writeValidated(result.settings, to: target, original: original) {
            try SettingsMerger.inspect($0).isFullyInstalled
        }

        let state = State(
            installedAt: now,
            originalStatusLine: result.originalStatusLine.flatMap { String(bytes: $0.rendered(), encoding: .utf8) },
            lastBackup: backup?.path)
        try io { try SecureFile.write(try Self.encoder.encode(state), to: stateURL) }
        Log.installer.notice("Enhanced Mode enabled")
        return state
    }

    // MARK: Uninstall

    /// Removes Kaisha's entries and restores the original status line. Idempotent. Returns the
    /// backup taken before the change (nil when nothing needed changing).
    @discardableResult
    public func uninstall(now: Date = Date()) throws -> URL? {
        let target = try resolveSettings()
        guard let original = try? Data(contentsOf: target) else {
            clearState()
            return nil
        }
        let updated = try merge { try SettingsMerger.uninstall(original, originalStatusLine: loadOriginal()) }
        guard try merge({ try SettingsMerger.inspect(original).isInstalled }) else {
            clearState()
            return nil
        }
        let backup = try io { try backups.save(original, now: now) }
        try writeValidated(updated, to: target, original: original) { try !SettingsMerger.inspect($0).isInstalled }
        clearState()
        Log.installer.notice("Enhanced Mode disabled")
        return backup
    }

    // MARK: Safety checks

    /// The real file to edit: follows a symlink only if it stays inside `$HOME` and ends at a regular file.
    func resolveSettings() throws -> URL {
        let url = locations.settings
        var info = stat()
        guard lstat(url.path, &info) == 0 else { return url }  // missing: created on install
        if info.st_mode & S_IFMT == S_IFLNK {
            let resolved = url.resolvingSymlinksInPath()
            let home = locations.homeDirectory.resolvingSymlinksInPath().path
            guard resolved.path.hasPrefix(home + "/") else { throw InstallError.symlinkOutsideHome }
            guard lstat(resolved.path, &info) == 0, info.st_mode & S_IFMT == S_IFREG else {
                throw InstallError.notARegularFile
            }
            return resolved
        }
        guard info.st_mode & S_IFMT == S_IFREG else { throw InstallError.notARegularFile }
        return url
    }

    func checkManagedPolicy() throws {
        guard let data = try? Data(contentsOf: locations.managedSettings), let policy = try? JSONValue(data: data)
        else {
            return
        }
        if policy["allowManagedHooksOnly"]?.bool == true || policy["disableAllHooks"]?.bool == true {
            throw InstallError.managedPolicyBlocksHooks
        }
    }

    // MARK: Writing

    private func writeValidated(_ data: Data, to target: URL, original: Data?, valid: (Data) throws -> Bool) throws {
        do {
            try write(data, target)
            let written = try Data(contentsOf: target)
            guard (try? valid(written)) == true else { throw InstallError.validationFailed }
        } catch {
            if let original {
                try? Self.atomicWrite(original, to: target)
            } else {
                try? FileManager.default.removeItem(at: target)
            }
            Log.installer.error("Settings write failed; original restored")
            throw error as? InstallError ?? InstallError.validationFailed
        }
    }

    /// Temp file in the same directory + `rename(2)`, keeping the original's permissions (new files: 0600).
    static func atomicWrite(_ data: Data, to target: URL) throws {
        let directory = target.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var info = stat()
        let mode = lstat(target.path, &info) == 0 ? info.st_mode & 0o777 : 0o600
        let temp = directory.appending(path: ".\(target.lastPathComponent).kaisha-\(UUID().uuidString).tmp")
        guard FileManager.default.createFile(atPath: temp.path, contents: data, attributes: [.posixPermissions: mode])
        else {
            throw InstallError.io("could not create a temporary file")
        }
        guard rename(temp.path, target.path) == 0 else {
            let code = errno
            try? FileManager.default.removeItem(at: temp)
            throw InstallError.io("rename failed (\(code))")
        }
    }

    private func installExecutable(_ source: URL, as name: String) throws {
        try FileManager.default.createDirectory(
            at: binDirectory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let destination = binDirectory.appending(path: name)
        let temp = binDirectory.appending(path: ".\(name).\(UUID().uuidString).tmp")
        try FileManager.default.copyItem(at: source, to: temp)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: temp.path)
        // Atomic replace, so a hook firing mid-install never runs a half-written binary.
        guard rename(temp.path, destination.path) == 0 else {
            try? FileManager.default.removeItem(at: temp)
            throw InstallError.io("could not install \(name)")
        }
    }

    // MARK: State

    func loadState() -> State? {
        guard let data = try? Data(contentsOf: stateURL) else { return nil }
        return try? Self.decoder.decode(State.self, from: data)
    }

    /// The original status line: from state, else rebuilt from the wrapper's command file.
    func loadOriginal() -> OrderedJSON? {
        if let text = loadState()?.originalStatusLine, let json = try? OrderedJSON.parse(Data(text.utf8)) {
            return json
        }
        if let data = try? Data(contentsOf: originalCommandURL), let command = String(bytes: data, encoding: .utf8),
            !command.isEmpty
        {
            return .object([("type", .string("command")), ("command", .string(command))])
        }
        return nil
    }

    private func clearState() {
        try? FileManager.default.removeItem(at: stateURL)
        try? FileManager.default.removeItem(at: originalCommandURL)
    }

    private func merge<T>(_ body: () throws -> T) throws -> T {
        do { return try body() } catch let error as SettingsMerger.MergeError { throw InstallError.merge(error) }
    }

    private func io<T>(_ body: () throws -> T) throws -> T {
        do { return try body() } catch let error as InstallError { throw error } catch {
            throw InstallError.io(String(describing: error))
        }
    }

    private static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
        return encoder
    }()

    private static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

extension EnhancedModeInstaller {
    // MARK: Helpers after an app update

    var helpersVersionURL: URL { binDirectory.appending(path: ".helpers-version", directoryHint: .notDirectory) }

    /// After an app update, replaces the installed bridge and status line wrapper in
    /// `~/.kaisha/bin` with the app's bundled copies when they differ. Only while Enhanced Mode
    /// is on (install state present), only helpers that are installed, and only from a build
    /// newer than the one that last wrote them (`bundleVersion`, CFBundleVersion) — an older copy
    /// of the app never downgrades them. Never touches settings.json. Returns what changed.
    @discardableResult
    public func refreshHelpers(bundleVersion: Int) throws -> [String] {
        guard loadState() != nil, let bridge = locations.bridgeSource, let wrapper = locations.wrapperSource
        else { return [] }
        let recorded =
            (try? String(contentsOf: helpersVersionURL, encoding: .utf8))
            .flatMap { Int($0.trimmingCharacters(in: .whitespacesAndNewlines)) } ?? 0
        guard bundleVersion > recorded else { return [] }
        var refreshed: [String] = []
        for (source, name) in [(bridge, "kaisha-bridge"), (wrapper, "kaisha-statusline.sh")] {
            let installed = binDirectory.appending(path: name)
            guard FileManager.default.fileExists(atPath: installed.path),
                FileManager.default.fileExists(atPath: source.path),
                !FileManager.default.contentsEqual(atPath: source.path, andPath: installed.path)
            else { continue }
            try io { try installExecutable(source, as: name) }
            refreshed.append(name)
        }
        try io { try SecureFile.write(Data("\(bundleVersion)\n".utf8), to: helpersVersionURL) }
        if !refreshed.isEmpty {
            Log.installer.notice(
                "Refreshed Enhanced Mode helpers: \(refreshed.joined(separator: ", "), privacy: .public)")
        }
        return refreshed
    }
}
