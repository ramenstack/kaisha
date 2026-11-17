import Foundation
import Synchronization

/// Receives hook and status line frames from `kaisha-bridge` over `~/.kaisha/run/ingest.sock`
/// (FR-9, PRD §12.1) and hands validated events to the pipeline through a bounded queue.
public final class IngestServer: Sendable {
    public struct Stats: Sendable, Equatable {
        public var socket = UnixSocketServer.Stats()
        public var accepted = 0
        public var invalid = 0
        public var dropped = 0
        public var lastEventAt: Date?
        public var lastError: String?
    }

    public let socketURL: URL
    private let server: UnixSocketServer
    private let queue: IngestQueue<IngestEvent>
    private let counters = Mutex(Stats())

    public init(
        kaishaHome: URL, capacity: Int = 10_000,
        peerAllowed: @escaping @Sendable (uid_t) -> Bool = { $0 == getuid() }
    ) {
        socketURL = kaishaHome.appending(path: "run/ingest.sock", directoryHint: .notDirectory)
        server = UnixSocketServer(socketURL: socketURL, peerAllowed: peerAllowed)
        queue = IngestQueue(capacity: capacity)
    }

    /// Starts listening. Returns false (and records the error) if the socket can't be bound;
    /// Kaisha then simply runs in zero-config mode.
    @discardableResult
    public func start() -> Bool {
        do {
            try server.start { [weak self] body in self?.receive(body) }
            counters.withLock { $0.lastError = nil }
            return true
        } catch {
            Log.ingest.error("Ingest socket unavailable: \(String(describing: error), privacy: .public)")
            counters.withLock { $0.lastError = String(describing: error) }
            return false
        }
    }

    private func receive(_ body: Data) {
        let now = Date()
        guard let event = IngestEvent.decode(body, receivedAt: now) else {
            counters.withLock { $0.invalid += 1 }
            return
        }
        counters.withLock {
            $0.accepted += 1
            $0.lastEventAt = now
        }
        queue.push(event, critical: event.isCritical)
    }

    public func stop() {
        server.stop()
        queue.finish()
    }

    /// Batches of events in arrival order. One consumer.
    public func events() -> AsyncStream<[IngestEvent]> {
        let queue = self.queue
        return AsyncStream { continuation in
            let task = Task {
                for await _ in queue.signals {
                    let batch = queue.drain()
                    if !batch.isEmpty { continuation.yield(batch) }
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }

    public var stats: Stats {
        var stats = counters.withLock { $0 }
        stats.socket = server.stats
        stats.dropped = queue.droppedCount
        return stats
    }
}
