import Darwin
import Foundation
import Testing

@testable import KaishaCore

/// An isolated home: fake `~/.claude`, `~/.kaisha`, Application Support and app-bundle binaries.
struct InstallerSandbox {
    let temp: TempDirectory
    let locations: EnhancedModeInstaller.Locations

    init(settings: String? = nil, managedPolicy: String? = nil) throws {
        temp = try TempDirectory()
        let home = temp.url.appending(path: "home")
        try temp.write(Data("#!/bin/sh\nexit 0\n".utf8), to: "bundle/kaisha-bridge")
        try temp.write(Data("#!/bin/sh\nexit 0\n".utf8), to: "bundle/kaisha-statusline.sh")
        if let settings { try temp.write(Data(settings.utf8), to: "home/.claude/settings.json") }
        if let managedPolicy { try temp.write(Data(managedPolicy.utf8), to: "managed-settings.json") }
        locations = EnhancedModeInstaller.Locations(
            settings: home.appending(path: ".claude/settings.json"), homeDirectory: home,
            kaishaHome: home.appending(path: ".kaisha"), appSupport: home.appending(path: "AppSupport"),
            bridgeSource: temp.url.appending(path: "bundle/kaisha-bridge"),
            wrapperSource: temp.url.appending(path: "bundle/kaisha-statusline.sh"),
            managedSettings: temp.url.appending(path: "managed-settings.json"))
    }

    var installer: EnhancedModeInstaller { EnhancedModeInstaller(locations: locations) }
    func settings() throws -> Data { try Data(contentsOf: locations.settings) }
    func mode(_ url: URL) throws -> Int {
        ((try FileManager.default.attributesOfItem(atPath: url.path))[.posixPermissions] as? NSNumber)?.intValue ?? -1
    }
}

@Suite("Enhanced Mode installer")
struct InstallerTests {
    let statusLineSettings = """
        {
          "statusLine": { "type": "command", "command": "bash ~/.claude/statusline-command.sh", "padding": 0 },
          "model": "opus"
        }
        """

    @Test("install backs up, merges, installs binaries and records the original status line")
    func install() throws {
        let box = try InstallerSandbox(settings: statusLineSettings)
        let original = try box.settings()
        let state = try box.installer.install(now: .t0)

        #expect(try SettingsMerger.inspect(try box.settings()).isFullyInstalled)
        let backup = try #require(state.lastBackup.map(URL.init(fileURLWithPath:)))
        #expect(try Data(contentsOf: backup) == original)
        #expect(try box.mode(backup) == 0o600)
        let bin = box.locations.kaishaHome.appending(path: "bin")
        #expect(FileManager.default.isExecutableFile(atPath: bin.appending(path: "kaisha-bridge").path))
        #expect(FileManager.default.isExecutableFile(atPath: bin.appending(path: "kaisha-statusline.sh").path))
        let command = try Data(contentsOf: box.locations.kaishaHome.appending(path: "original-statusline"))
        #expect(String(bytes: command, encoding: .utf8) == "bash ~/.claude/statusline-command.sh")
        #expect(state.originalStatusLine?.contains("padding") == true)
        #expect(box.installer.status().inspection?.isFullyInstalled == true)
    }

    @Test("install is idempotent and keeps the original status line across re-installs")
    func idempotent() throws {
        let box = try InstallerSandbox(settings: statusLineSettings)
        try box.installer.install(now: .t0)
        let first = try box.settings()
        try box.installer.install(now: .t0.plus(1))
        #expect(try box.settings() == first)
        try box.installer.uninstall(now: .t0.plus(2))
        let restored = try OrderedJSON.parse(try box.settings())
        #expect(restored["statusLine"]?["command"]?.stringValue == "bash ~/.claude/statusline-command.sh")
    }

    @Test("install → uninstall leaves settings semantically equal to the original; uninstall twice is a no-op")
    func roundTrip() throws {
        let box = try InstallerSandbox(settings: statusLineSettings)
        let original = try OrderedJSON.parse(try box.settings())
        try box.installer.install(now: .t0)
        let backup = try box.installer.uninstall(now: .t0.plus(1))
        #expect(backup != nil)
        #expect(try OrderedJSON.parse(try box.settings()).semanticallyEquals(original))
        #expect(try box.installer.uninstall(now: .t0.plus(2)) == nil)
        #expect(box.installer.status().state == nil)
    }

    @Test("a missing settings file is created (0600) and removed content-wise on uninstall")
    func missingSettings() throws {
        let box = try InstallerSandbox()
        let state = try box.installer.install(now: .t0)
        #expect(state.lastBackup == nil)
        #expect(try box.mode(box.locations.settings) == 0o600)
        try box.installer.uninstall(now: .t0.plus(1))
        #expect(String(bytes: try box.settings(), encoding: .utf8) == "{}\n")
    }

    @Test("uninstall without saved state still restores the status line from the wrapper's command file")
    func uninstallWithoutState() throws {
        let box = try InstallerSandbox(settings: statusLineSettings)
        try box.installer.install(now: .t0)
        try FileManager.default.removeItem(at: box.installer.stateURL)
        try box.installer.uninstall(now: .t0.plus(1))
        let restored = try OrderedJSON.parse(try box.settings())
        #expect(restored["statusLine"]?["command"]?.stringValue == "bash ~/.claude/statusline-command.sh")
        #expect(restored["hooks"] == nil)
    }

    @Test("invalid JSON is refused and left untouched")
    func invalidJSON() throws {
        let box = try InstallerSandbox(settings: "{ // comment\n \"a\": 1 }")
        let before = try box.settings()
        #expect(throws: EnhancedModeInstaller.InstallError.merge(.invalidJSON)) { try box.installer.install() }
        #expect(try box.settings() == before)
        #expect(!FileManager.default.fileExists(atPath: box.locations.kaishaHome.appending(path: "bin").path))
    }

    @Test("a managed policy that blocks user hooks is refused")
    func managedPolicy() throws {
        let box = try InstallerSandbox(settings: "{}", managedPolicy: #"{"allowManagedHooksOnly": true}"#)
        #expect(throws: EnhancedModeInstaller.InstallError.managedPolicyBlocksHooks) { try box.installer.install() }
    }

    @Test("a symlink inside $HOME is followed and kept; one leading outside is refused")
    func symlinks() throws {
        let inside = try InstallerSandbox()
        let dotfiles = inside.temp.url.appending(path: "home/dotfiles/claude-settings.json")
        try inside.temp.write(Data("{}".utf8), to: "home/dotfiles/claude-settings.json")
        try FileManager.default.createDirectory(
            at: inside.locations.settings.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: inside.locations.settings, withDestinationURL: dotfiles)
        try inside.installer.install()
        #expect(try SettingsMerger.inspect(try Data(contentsOf: dotfiles)).isFullyInstalled)
        var info = stat()
        #expect(lstat(inside.locations.settings.path, &info) == 0 && info.st_mode & S_IFMT == S_IFLNK)

        let outside = try InstallerSandbox()
        try outside.temp.write(Data("{}".utf8), to: "elsewhere/settings.json")
        try FileManager.default.createDirectory(
            at: outside.locations.settings.deletingLastPathComponent(), withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(
            at: outside.locations.settings,
            withDestinationURL: outside.temp.url.appending(path: "elsewhere/settings.json"))
        #expect(throws: EnhancedModeInstaller.InstallError.symlinkOutsideHome) { try outside.installer.install() }
    }

    @Test("a directory in place of settings.json is refused")
    func notAFile() throws {
        let box = try InstallerSandbox()
        try FileManager.default.createDirectory(at: box.locations.settings, withIntermediateDirectories: true)
        #expect(throws: EnhancedModeInstaller.InstallError.notARegularFile) { try box.installer.install() }
    }

    @Test("a write that fails validation is rolled back to the original")
    func autoRestore() throws {
        let box = try InstallerSandbox(settings: statusLineSettings)
        let original = try box.settings()
        let corrupting = EnhancedModeInstaller(locations: box.locations) { _, url in
            try Data("{ broken".utf8).write(to: url)
        }
        #expect(throws: EnhancedModeInstaller.InstallError.validationFailed) { try corrupting.install() }
        #expect(try box.settings() == original)
    }

    @Test("missing app binaries are refused before anything is written")
    func missingBinaries() throws {
        let box = try InstallerSandbox(settings: "{}")
        var locations = box.locations
        locations.bridgeSource = nil
        #expect(throws: EnhancedModeInstaller.InstallError.missingBinaries) {
            try EnhancedModeInstaller(locations: locations).install()
        }
        #expect(String(bytes: try box.settings(), encoding: .utf8) == "{}")
    }

    @Test("preview shows exactly the lines Enable adds")
    func preview() throws {
        let box = try InstallerSandbox(settings: statusLineSettings)
        let preview = try box.installer.previewInstall()
        #expect(preview.diff.contains { $0.kind == .added && $0.text.contains("kaisha-bridge hook") })
        #expect(preview.diff.contains { $0.kind == .removed && $0.text.contains("statusline-command.sh") })
        #expect(try box.settings() == Data(statusLineSettings.utf8))  // preview writes nothing
    }

    @Test("line diff marks additions and removals")
    func lineDiff() {
        let diff = LineDiff.diff("a\nb\nc\n", "a\nx\nc\nd\n")
        #expect(diff.map(\.kind) == [.same, .added, .removed, .same, .added])
    }

    @Test(
        "after an app update the installed helpers are refreshed: only while on, only when newer, only when different")
    func refreshHelpers() throws {
        let sandbox = try InstallerSandbox(settings: statusLineSettings)
        // Enhanced Mode off: nothing installed, so nothing is touched.
        #expect(try sandbox.installer.refreshHelpers(bundleVersion: 10).isEmpty)
        #expect(!FileManager.default.fileExists(atPath: sandbox.locations.kaishaHome.appending(path: "bin").path))

        try sandbox.installer.install(now: .t0)
        let settingsBefore = try sandbox.settings()
        #expect(try sandbox.installer.refreshHelpers(bundleVersion: 10).isEmpty)  // identical: no-op

        try sandbox.temp.write(Data("#!/bin/sh\n# v2\nexit 0\n".utf8), to: "bundle/kaisha-statusline.sh")
        #expect(try sandbox.installer.refreshHelpers(bundleVersion: 10).isEmpty)  // not newer than recorded
        #expect(try sandbox.installer.refreshHelpers(bundleVersion: 9).isEmpty)  // an older app never downgrades
        #expect(try sandbox.installer.refreshHelpers(bundleVersion: 11) == ["kaisha-statusline.sh"])
        let installed = sandbox.locations.kaishaHome.appending(path: "bin/kaisha-statusline.sh")
        #expect(try String(contentsOf: installed, encoding: .utf8).contains("# v2"))
        #expect(try sandbox.mode(installed) == 0o755)
        #expect(try sandbox.settings() == settingsBefore)  // never touches settings.json

        // A symlink planted at the destination is replaced, not written through.
        let target = sandbox.temp.url.appending(path: "elsewhere.sh")
        try Data("untouched".utf8).write(to: target)
        try FileManager.default.removeItem(at: installed)
        try FileManager.default.createSymbolicLink(at: installed, withDestinationURL: target)
        try sandbox.temp.write(Data("#!/bin/sh\n# v3\nexit 0\n".utf8), to: "bundle/kaisha-statusline.sh")
        #expect(try sandbox.installer.refreshHelpers(bundleVersion: 12) == ["kaisha-statusline.sh"])
        #expect(try String(contentsOf: target, encoding: .utf8) == "untouched")
        #expect(try String(contentsOf: installed, encoding: .utf8).contains("# v3"))

        // After Disable, helpers left in ~/.kaisha/bin are no longer refreshed.
        try sandbox.installer.uninstall()
        try sandbox.temp.write(Data("#!/bin/sh\n# v4\nexit 0\n".utf8), to: "bundle/kaisha-statusline.sh")
        #expect(try sandbox.installer.refreshHelpers(bundleVersion: 13).isEmpty)
    }
}
