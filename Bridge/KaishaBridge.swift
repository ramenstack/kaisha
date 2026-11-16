import ArgumentParser
import Foundation

/// `kaisha-bridge` — the tiny helper Claude Code hooks and the status line wrapper call.
struct KaishaBridge: ParsableCommand {
    static let version = "0.1.0"

    static let configuration = CommandConfiguration(
        commandName: "kaisha-bridge",
        abstract: "Forwards Claude Code hook and status line events to Kaisha.",
        version: version,
        subcommands: [StatusLine.self, Version.self]
    )
}

extension KaishaBridge {
    /// `kaisha-bridge statusline` — receives a status line snapshot on stdin (Phase 1 forwards it).
    struct StatusLine: ParsableCommand {
        static let configuration = CommandConfiguration(
            commandName: "statusline",
            abstract: "Receive a status line snapshot on stdin. Prints nothing."
        )

        func run() {
            _ = BridgeIO.readStdin(limit: HookCommand.maxInputBytes)
        }
    }

    struct Version: ParsableCommand {
        static let configuration = CommandConfiguration(abstract: "Print the bridge version.")

        func run() {
            print(KaishaBridge.version)
        }
    }
}
