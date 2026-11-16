import Foundation

/// `kaisha-bridge hook` — receives a Claude Code hook payload on stdin.
///
/// Contract: never writes to stdout, always exits 0, bounded input and time.
/// Phase 0: drains stdin only. Phase 1 forwards the payload over the Unix socket.
enum HookCommand {
    static let maxInputBytes = 256 * 1024

    static func run() {
        _ = BridgeIO.readStdin(limit: maxInputBytes)
    }
}

enum BridgeIO {
    /// Reads at most `limit` bytes from stdin, then discards the rest so the writer never blocks.
    static func readStdin(limit: Int) -> Data {
        let handle = FileHandle.standardInput
        let data = (try? handle.read(upToCount: limit)) ?? Data()
        while let extra = try? handle.read(upToCount: 64 * 1024), !extra.isEmpty {}
        return data
    }
}
