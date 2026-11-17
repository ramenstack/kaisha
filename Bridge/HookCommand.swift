import Darwin
import Foundation
import KaishaCore

/// `kaisha-bridge hook` and `kaisha-bridge statusline`: forward stdin to Kaisha.
///
/// Contract (PRD FR-9, §12.2): never writes to stdout, always exits 0, finishes within 150 ms.
/// The payload is minimized to allow-listed fields before it leaves this process. If Kaisha
/// isn't running, the event is dropped silently.
enum Forwarder {
    static let budget: Duration = .milliseconds(150)

    static func run(_ kind: IngestEnvelope.Kind) -> Never {
        signal(SIGPIPE, SIG_IGN)
        // Hard stop: whatever happens (a stalled stdin, a slow socket), exit 0 within the budget.
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + .milliseconds(140)) { exit(0) }

        let start = ContinuousClock.now
        let input = BridgeIO.readStdin(limit: PayloadMinimizer.maxInputBytes)
        let payload = kind == .hook ? PayloadMinimizer.hook(input) : PayloadMinimizer.statusLine(input)
        if let payload,
            let frame = Frame.encode(
                IngestEnvelope.body(kind: kind, payload: payload, sentAt: Date(), bridgeVersion: KaishaBridge.version))
        {
            let remaining = budget - start.duration(to: .now) - .milliseconds(15)
            if remaining > .zero { UnixSocketClient.send(frame, to: BridgeIO.socketPath, deadline: remaining) }
        }
        exit(0)
    }
}

enum BridgeIO {
    /// `$KAISHA_HOME/run/ingest.sock` (default `~/.kaisha/run/ingest.sock`).
    static var socketPath: String {
        Paths.resolve().kaishaHome.appending(path: "run/ingest.sock").path
    }

    /// Reads at most `limit` bytes from stdin, then discards the rest so the writer never blocks.
    /// Oversized input returns empty data (it can't be parsed anyway).
    static func readStdin(limit: Int) -> Data {
        let handle = FileHandle.standardInput
        let data = (try? handle.read(upToCount: limit)) ?? Data()
        var overflow = false
        while let extra = try? handle.read(upToCount: 64 * 1024), !extra.isEmpty { overflow = true }
        return overflow ? Data() : data
    }
}
