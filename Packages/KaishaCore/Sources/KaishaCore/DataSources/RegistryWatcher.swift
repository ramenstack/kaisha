import Foundation

/// Watches every root's `sessions/` directory with FSEvents, plus a periodic safety rescan,
/// and emits the full set of live entries whenever it changes (PRD FR-1).
public actor RegistryWatcher {
    private let roots: [ClaudeRoot]
    private let scanner: RegistryScanner
    private let rescanInterval: Duration
    private var monitors: [String: FSEventsMonitor] = [:]
    private var continuation: AsyncStream<[RegistryScan]>.Continuation?
    private var lastEmitted: [RegistryScan]?
    private var pollTask: Task<Void, Never>?

    public init(
        roots: [ClaudeRoot], scanner: RegistryScanner = RegistryScanner(), rescanInterval: Duration = .seconds(3)
    ) {
        self.roots = roots
        self.scanner = scanner
        self.rescanInterval = rescanInterval
    }

    /// Starts watching and returns the stream of scans. Call once.
    public func updates() -> AsyncStream<[RegistryScan]> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: [RegistryScan].self, bufferingPolicy: .bufferingNewest(1))
        self.continuation = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.stop() }
        }
        rescan()
        startPolling()
        return stream
    }

    public func stop() {
        pollTask?.cancel()
        pollTask = nil
        monitors.values.forEach { $0.stop() }
        monitors.removeAll()
        continuation?.finish()
        continuation = nil
    }

    /// Re-reads all roots and emits if anything changed.
    public func rescan() {
        let scans = roots.map(scanner.scan)
        ensureMonitors()
        guard scans != lastEmitted else { return }
        lastEmitted = scans
        continuation?.yield(scans)
    }

    private func startPolling() {
        let interval = rescanInterval
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: interval)
                await self?.rescan()
            }
        }
    }

    /// Creates FSEvents monitors for session directories that exist (they may appear later).
    private func ensureMonitors() {
        for root in roots where monitors[root.id] == nil {
            let directory = root.sessionsDirectory.path
            guard FileManager.default.fileExists(atPath: directory) else { continue }
            let monitor = FSEventsMonitor(paths: [directory]) { [weak self] in
                Task { await self?.rescan() }
            }
            if monitor.start() {
                monitors[root.id] = monitor
                Log.ingest.debug("Watching sessions directory for root \(root.id, privacy: .public)")
            }
        }
    }
}
