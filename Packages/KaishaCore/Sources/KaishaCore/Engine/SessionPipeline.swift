import Foundation

/// Wires the data sources into the reducer and desk allocator and publishes `OfficeSnapshot`s.
public actor SessionPipeline {
    private let registry: RegistryWatcher
    private let poller: AgentsPoller
    private let tailer: TranscriptTailer
    private let ingest: IngestServer?
    private let limitsStore: PlanLimitsStore
    private var limits: [String: PlanLimits]
    private var privacy: ToolTargetPrivacy = .redacted
    private let homePath: String
    private var transcriptHints: [String: String] = [:]
    private let usage: UsageEngine
    private var usageSummary = UsageSummary.empty
    private var lastSummaryAt: Date?
    private var liveTranscripts: Set<TranscriptTailer.LiveSession> = []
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
        config: StateReducer.Config = StateReducer.Config(),
        priceTableURL: URL? = nil,
        transcriptConfig: TranscriptTailer.Config = TranscriptTailer.Config(),
        enableIngest: Bool = true
    ) {
        let cli = ClaudeCLILocator().locate(environment: environment, home: paths.homeDirectory)
        self.registry = RegistryWatcher(roots: paths.claudeRoots, scanner: RegistryScanner(liveness: liveness))
        self.poller = AgentsPoller(
            roots: paths.claudeRoots, executable: cli, runner: runner, environment: environment,
            homeDirectory: paths.homeDirectory)
        let usage = UsageEngine(
            appSupport: paths.appSupport, prices: PriceTable.load(bundled: priceTableURL, appSupport: paths.appSupport),
            window: transcriptConfig.window)
        self.usage = usage
        self.tailer = TranscriptTailer(
            roots: paths.claudeRoots, cursors: usage.initialCursors, config: transcriptConfig)
        self.ingest = enableIngest ? IngestServer(kaishaHome: paths.kaishaHome) : nil
        self.limitsStore = PlanLimitsStore(appSupport: paths.appSupport)
        self.limits = limitsStore.load()
        self.homePath = paths.homeDirectory.path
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
        let transcriptBatches = await tailer.batches()
        if let ingest {
            health.ingestListening = ingest.start()
            health.ingestError = ingest.stats.lastError
            let ingestEvents = ingest.events()
            tasks.append(
                Task(priority: .userInitiated) { [weak self] in
                    for await batch in ingestEvents { await self?.handleIngest(batch) }
                })
        }
        tasks.append(
            Task { [weak self] in
                for await scans in registryUpdates { await self?.handleRegistry(scans) }
            })
        tasks.append(
            Task { [weak self] in
                for await event in agentEvents { await self?.handleAgents(event) }
            })
        tasks.append(
            Task(priority: .utility) { [weak self] in
                for await batch in transcriptBatches { await self?.handleTranscripts(batch) }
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
        await tailer.stop()
        ingest?.stop()
        await usage.flush(now: Date(), force: true)
        continuation?.finish()
        continuation = nil
    }

    // MARK: Handlers

    private func handleRegistry(_ scans: [RegistryScan]) async {
        let now = Date()
        health.registryLastScan = now
        health.missingRoots = scans.filter { !$0.rootExists }.map(\.rootId)
        reducer.applyRegistry(scans, now: now)
        await updateLiveTranscripts()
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

    private func handleTranscripts(_ batch: TranscriptTailer.Batch) async {
        let now = Date()
        await usage.apply(batch, now: now)
        health.transcriptsLastRead = now
        health.transcriptBacklogBytes = batch.backlogBytes
        reducer.applyTranscript(batch.sessions, now: now)
        if !batch.deltas.isEmpty || usageSummary.isComplete != batch.caughtUp {
            await refreshUsageSummary(now: now)
        }
        await publish(now: now)
    }

    private func handleTick() async {
        let now = Date()
        var changed = reducer.tick(now: now)
        if lastSummaryAt.map({ now.timeIntervalSince($0) >= 60 }) ?? true {
            // Keeps "today" correct across midnight even when nothing new was read.
            let before = usageSummary
            await refreshUsageSummary(now: now)
            changed = changed || usageSummary != before
        }
        if changed { await publish(now: now) }
    }

    private func refreshUsageSummary(now: Date) async {
        usageSummary = await usage.summary(now: now)
        lastSummaryAt = now
    }

    /// Hook and status line events (Enhanced Mode). Needs-you changes publish immediately.
    private func handleIngest(_ events: [IngestEvent]) async {
        let now = Date()
        for event in events {
            switch event {
            case .hook(let hook):
                health.hooksLastEvent = now
                if let path = hook.transcriptPath { transcriptHints[hook.sessionId] = path }
                let target = Redactor.target(
                    tool: hook.toolName, hints: hook.tool, privacy: privacy, homeDirectory: homePath)
                reducer.applyHook(hook, target: target, now: now)
            case .statusLine(let snapshot):
                health.statusLineLastEvent = now
                await applyStatusLine(snapshot, now: now)
            }
        }
        if let ingest { health.ingestInvalidFrames = ingest.stats.invalid }
        await poller.setRelaxed(health.hooksLastEvent.map { now.timeIntervalSince($0) < 600 } ?? false)
        await updateLiveTranscripts()
        await publish(now: now)
    }

    private func applyStatusLine(_ snapshot: StatusLineSnapshot, now: Date) async {
        let rootId = reducer.sessions[snapshot.sessionId]?.rootId ?? ClaudeRoot.defaultId
        if snapshot.fiveHour != nil || snapshot.sevenDay != nil {
            limits[rootId] = PlanLimits(
                rootId: rootId, capturedAt: now, fiveHour: snapshot.fiveHour, sevenDay: snapshot.sevenDay)
            limitsStore.save(limits)
        }
        if let cost = snapshot.costUSD {
            await usage.setStatusLineCost(sessionId: snapshot.sessionId, usd: cost, now: now)
            await refreshUsageSummary(now: now)
        }
        reducer.applyStatusLine(snapshot, now: now)
    }

    public func setPrivacy(_ privacy: ToolTargetPrivacy) {
        self.privacy = privacy
    }

    private func updateLiveTranscripts() async {
        let live = Set(
            reducer.sessions.values.map {
                TranscriptTailer.LiveSession(
                    rootId: $0.rootId, sessionId: $0.id, transcriptPath: transcriptHints[$0.id])
            })
        guard live != liveTranscripts else { return }
        liveTranscripts = live
        await tailer.setLiveSessions(Array(live))
    }

    private func publish(now: Date) async {
        await poller.setFastMode(reducer.needsYouCount > 0)

        let ordered = reducer.orderedSessions
        let assignment = desks.assign(ordered.map(\.id), now: now)
        var seated: [SessionState] = []
        var overflow: [SessionState] = []
        for var session in ordered {
            session.deskIndex = assignment[session.id].flatMap { $0 }
            session.usage = usageSummary.bySession[session.id]
            if case .rateLimited(nil) = session.activity, let resets = limits[session.rootId]?.exhaustedResetsAt {
                session.activity = .rateLimited(resetsAt: resets)
            }
            if session.deskIndex == nil { overflow.append(session) } else { seated.append(session) }
        }
        seated.sort { ($0.deskIndex ?? 0) < ($1.deskIndex ?? 0) }
        saveDesksIfNeeded(assignment)

        let snapshot = OfficeSnapshot(
            seated: seated, overflow: overflow, needsYouCount: reducer.needsYouCount, health: health,
            usage: usageSummary,
            limits: limits[ClaudeRoot.defaultId] ?? limits.values.max { $0.capturedAt < $1.capturedAt },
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
        copy.health.transcriptsLastRead = nil
        copy.health.hooksLastEvent = nil
        copy.health.statusLineLastEvent = nil
        return copy
    }
}
