import Foundation

/// Wires the data sources into the reducer and desk allocator and publishes `OfficeSnapshot`s.
public actor SessionPipeline {
    private let registry: RegistryWatcher
    private let poller: AgentsPoller
    private let deskStore: DeskStore
    private var reducer: StateReducer
    private var desks: DeskAllocator
    private var health = SourceHealth()
    private var continuation: AsyncStream<OfficeSnapshot>.Continuation?
    private var tasks: [Task<Void, Never>] = []
    private var lastSnapshot: OfficeSnapshot?
    private var lastSavedDesks: [String: Int] = [:]

    public init(
        paths: Paths,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        runner: any ProcessRunning = ProcessRunner(),
        liveness: any ProcessLivenessChecking = DarwinProcessLiveness(),
        config: StateReducer.Config = StateReducer.Config()
    ) {
        let cli = ClaudeCLILocator().locate(environment: environment, home: paths.homeDirectory)
        self.registry = RegistryWatcher(roots: paths.claudeRoots, scanner: RegistryScanner(liveness: liveness))
        self.poller = AgentsPoller(
            roots: paths.claudeRoots, executable: cli, runner: runner, environment: environment,
            homeDirectory: paths.homeDirectory)
        self.deskStore = DeskStore(appSupport: paths.appSupport)
        self.reducer = StateReducer(config: config)
        self.desks = DeskAllocator(records: deskStore.load())
        self.health.claudeCLIPath = cli?.path
    }

    /// Starts all sources and returns the snapshot stream. Call once.
    public func snapshots() async -> AsyncStream<OfficeSnapshot> {
        let (stream, continuation) = AsyncStream.makeStream(
            of: OfficeSnapshot.self, bufferingPolicy: .bufferingNewest(1))
        self.continuation = continuation
        continuation.onTermination = { [weak self] _ in
            Task { await self?.stop() }
        }

        let registryUpdates = await registry.updates()
        let agentEvents = await poller.events()
        tasks.append(
            Task { [weak self] in
                for await scans in registryUpdates { await self?.handleRegistry(scans) }
            })
        tasks.append(
            Task { [weak self] in
                for await event in agentEvents { await self?.handleAgents(event) }
            })
        tasks.append(
            Task { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(1))
                    await self?.handleTick()
                }
            })
        return stream
    }

    public func stop() async {
        tasks.forEach { $0.cancel() }
        tasks.removeAll()
        await registry.stop()
        await poller.stop()
        continuation?.finish()
        continuation = nil
    }

    // MARK: Handlers

    private func handleRegistry(_ scans: [RegistryScan]) async {
        let now = Date()
        health.registryLastScan = now
        health.missingRoots = scans.filter { !$0.rootExists }.map(\.rootId)
        reducer.applyRegistry(scans, now: now)
        await poller.trigger()
        await publish(now: now)
    }

    private func handleAgents(_ event: AgentsPoller.Event) async {
        let now = Date()
        switch event {
        case .snapshot(let snapshot):
            health.agentsLastSuccess = now
            health.agentsLastError = nil
            reducer.applyAgents(snapshot, now: now)
        case .unavailable(_, let reason):
            health.agentsLastError = reason
        }
        await publish(now: now)
    }

    private func handleTick() async {
        let now = Date()
        if reducer.tick(now: now) {
            await publish(now: now)
        }
    }

    private func publish(now: Date) async {
        await poller.setFastMode(reducer.needsYouCount > 0)

        let ordered = reducer.orderedSessions
        let assignment = desks.assign(ordered.map(\.id), now: now)
        var seated: [SessionState] = []
        var overflow: [SessionState] = []
        for var session in ordered {
            session.deskIndex = assignment[session.id].flatMap { $0 }
            if session.deskIndex == nil { overflow.append(session) } else { seated.append(session) }
        }
        seated.sort { ($0.deskIndex ?? 0) < ($1.deskIndex ?? 0) }
        saveDesksIfNeeded(assignment)

        let snapshot = OfficeSnapshot(
            seated: seated, overflow: overflow, needsYouCount: reducer.needsYouCount, health: health,
            generatedAt: now)
        guard snapshot.withoutTimestamp != lastSnapshot?.withoutTimestamp else { return }
        lastSnapshot = snapshot
        continuation?.yield(snapshot)
    }

    private func saveDesksIfNeeded(_ assignment: [String: Int?]) {
        let current = assignment.compactMapValues { $0 }
        guard current != lastSavedDesks else { return }
        lastSavedDesks = current
        deskStore.save(desks.records)
    }
}

extension OfficeSnapshot {
    /// Equality ignoring timestamps that change every publish.
    fileprivate var withoutTimestamp: OfficeSnapshot {
        var copy = self
        copy.generatedAt = .distantPast
        copy.health.registryLastScan = nil
        copy.health.agentsLastSuccess = nil
        return copy
    }
}
