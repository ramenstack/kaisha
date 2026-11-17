import Foundation
import Synchronization

/// Bounded hand-off between socket threads and the state engine (PRD §12.1 "Rate limiting"):
/// under pressure the oldest non-critical items are dropped first; critical items are never dropped.
public final class IngestQueue<Element: Sendable>: Sendable {
    private struct State {
        var items: [(element: Element, critical: Bool)] = []
        var dropped = 0
    }

    private let state = Mutex(State())
    private let capacity: Int
    private let signal: AsyncStream<Void>.Continuation
    /// Yields once per burst of pushes; drain with `drain()` after each signal.
    public let signals: AsyncStream<Void>

    public init(capacity: Int = 10_000) {
        self.capacity = max(1, capacity)
        (signals, signal) = AsyncStream.makeStream(of: Void.self, bufferingPolicy: .bufferingNewest(1))
    }

    public func push(_ element: Element, critical: Bool) {
        state.withLock { state in
            if state.items.count >= capacity {
                if let index = state.items.firstIndex(where: { !$0.critical }) {
                    state.items.remove(at: index)
                    state.dropped += 1
                } else if !critical {
                    state.dropped += 1
                    return
                }
                // Only critical items queued and this one is critical too: keep it (never dropped).
            }
            state.items.append((element, critical))
        }
        signal.yield()
    }

    /// Removes and returns everything queued, oldest first.
    public func drain() -> [Element] {
        state.withLock { state in
            let items = state.items.map(\.element)
            state.items.removeAll(keepingCapacity: true)
            return items
        }
    }

    public var count: Int { state.withLock { $0.items.count } }
    public var droppedCount: Int { state.withLock { $0.dropped } }

    public func finish() { signal.finish() }
}
