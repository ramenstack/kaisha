import ArgumentParser
import Foundation

/// `kaisha-bridge` — the tiny helper Claude Code hooks and the status line wrapper call.
struct KaishaBridge: ParsableCommand {
    static let version = "0.1.0"

    static let configuration = CommandConfiguration(
        commandName: "kaisha-bridge",
        abstract: "Forwards Claude Code hook and status line events to Kaisha.",
        version: version,
        subcommands: [StatusLine.self, Doctor.self, Uninstall.self, Version.self]
    )
}

extension KaishaBridge {
    /// `kaisha-bridge statusline` — forwards a status line snapshot. Handled by the fast path in
    /// `main.swift`; declared here so `--help` lists it.
    struct StatusLine: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "statusline",
            abstract: "Forward a status line snapshot on stdin to Kaisha. Prints nothing."
        )

        func run() { Forwarder.run(.statusline) }
    }

    struct Version: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Print the bridge version.")

        func run() {
            print(KaishaBridge.version)
        }
    }
}
