import Foundation

extension SessionPipeline {
    /// Close Session (FR-31, ADR-0005).
    ///
    /// The command is rebuilt from the pipeline's own state, not the UI's copy, and runs only if it
    /// is still exactly what the user confirmed. Nothing runs when the session is gone, leaving or
    /// finished, when another session reports the same short id, or when a stop for it is already
    /// in flight. Afterwards an early `claude agents` poll lets the salaryman leave within seconds.
    public func closeSession(id: String, confirmed: SessionCloser.Command) async -> SessionCloser.Outcome {
        guard !closing.contains(id) else { return .failed("it's already being closed") }
        guard let session = reducer.sessions[id], let command = SessionCloser.command(for: session) else {
            return .notClosable
        }
        guard command == confirmed else { return .failed("it changed since you confirmed; try again") }
        guard reducer.sessions.values.count(where: { $0.agentId == command.agentId }) == 1 else {
            return .failed("two sessions report the same id, so Kaisha won't guess")
        }

        closing.insert(id)
        let outcome = await closer.run(command)
        closing.remove(id)

        diagnosticsLog.record(
            .agents, kind: outcome == .stopped ? "stop ok" : "stop failed", session: String(id.prefix(8)), at: Date())
        if outcome == .stopped {
            Log.state.info("Stopped a background session on request")
        } else {
            Log.state.error("Stopping a background session failed")
        }
        await poller.trigger()
        return outcome
    }
}
