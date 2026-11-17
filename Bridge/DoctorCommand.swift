import ArgumentParser
import Darwin
import Foundation
import KaishaCore

extension KaishaBridge {
    /// `kaisha-bridge doctor` — integration health for support and Diagnostics (PRD §12.2).
    struct Doctor: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Print Enhanced Mode integration health.")

        @Flag(name: .long, help: "Machine-readable output.")
        var json = false

        func run() throws {
            let paths = Paths.resolve()
            let installer = EnhancedModeInstaller(locations: .init(paths: paths))
            let status = installer.status()
            let socket = paths.kaishaHome.appending(path: "run/ingest.sock").path
            var info = stat()
            let socketPresent = lstat(socket, &info) == 0 && info.st_mode & S_IFMT == S_IFSOCK
            let report: [String: Any] = [
                "bridgeVersion": KaishaBridge.version,
                "socketPresent": socketPresent,
                "kaishaListening": socketPresent && UnixSocketClient.canConnect(to: socket),
                "binariesInstalled": status.binariesInstalled,
                "hooksInstalled": status.inspection?.installedEvents.count ?? 0,
                "hooksExpected": SettingsMerger.events.count,
                "statusLineWrapped": status.inspection?.statusLineWrapped ?? false,
                "hooksDisabledBySettings": status.inspection?.hooksDisabled ?? false,
                "settingsProblem": status.inspectionError.map { String(describing: $0) } ?? "",
            ]
            if json {
                let data = try JSONSerialization.data(withJSONObject: report, options: [.sortedKeys, .prettyPrinted])
                print(String(bytes: data, encoding: .utf8) ?? "{}")
                return
            }
            let mode =
                status.inspection?.isFullyInstalled == true
                ? "installed" : status.inspection?.isInstalled == true ? "partially installed" : "off"
            let listening = report["kaishaListening"] as? Bool == true
            print("kaisha-bridge \(KaishaBridge.version)")
            print("Enhanced Mode:   \(mode)")
            print("Hooks:           \(report["hooksInstalled"] ?? 0) of \(SettingsMerger.events.count) events")
            print("Status line:     \(status.inspection?.statusLineWrapped == true ? "wrapped" : "not wrapped")")
            print("Bridge binaries: \(status.binariesInstalled ? "present" : "missing")")
            print("Kaisha app:      \(listening ? "listening" : "not running")")
            if status.inspection?.hooksDisabled == true {
                print("Warning: disableAllHooks is set; hooks will not run.")
            }
            if let problem = status.inspectionError { print("Settings problem: \(problem)") }
        }
    }

    /// `kaisha-bridge uninstall` — the same code path as the in-app Disable (FR-8).
    struct Uninstall: ParsableCommand {
        static let configuration = CommandConfiguration(
            abstract: "Remove Kaisha's hooks and restore your original status line in settings.json.")

        func run() throws {
            let installer = EnhancedModeInstaller(locations: .init(paths: Paths.resolve()))
            do {
                if let backup = try installer.uninstall() {
                    print("Enhanced Mode removed. Backup of the previous settings: \(backup.path)")
                    print("Restart running sessions to stop their hooks.")
                } else {
                    print("Enhanced Mode was not installed; nothing changed.")
                }
            } catch {
                FileHandle.standardError.write(Data("Uninstall failed: \(error)\n".utf8))
                throw ExitCode.failure
            }
        }
    }
}
