import Foundation

/// Wires the data sources into the reducer and desk allocator and publishes `OfficeSnapshot`s.
public actor SessionPipeline {
    let registry: RegistryWatcher
    let poller: AgentsPoller
    let closer: SessionCloser
    /// Sessions with a `claude stop` in flight (one at a time per session).
    var closing: Set<String> = []
    let tailer: TranscriptTailer
    let ingest: IngestServer?
    let prWatcher: PRWatcher?
    var prCandidates: [PRWatcher.Candidate] = []
    let limitsStore: PlanLimitsStore
    var limits: [String: PlanLimits]
    /// Plan-limit checks for sessions that don't run the status line (ADR-0007); nil without a root.
    let limitsChecker: PlanLimitsChecker?
    var limitsSchedule = LimitsCheckSchedule()
    var privacy: ToolTargetPrivacy = .redacted
    /// Quiet time before the waiting room (FR-32); nil turns it off.
    var waitingRoomAfter = WaitingRoom.threshold(hours: WaitingRoom.defaultHours)
    /// Time in the waiting room before a session is removed from it (FR-32); nil keeps it.
    var waitingRoomRemoveAfter = WaitingRoom.removeThreshold(hours: WaitingRoom.defaultRemoveHours)
    /// Desk indices nearest the windows first (FR-33); the app sets it from its layout.
    var windowDeskOrder: [Int] = Array(0..<12)
    /// Who was waiting, removed or in the back zone at the last publish. These change with the clock
    /// alone, so the tick republishes when they do.
    var lastPlacement = Placement()
    /// Pin Desk: session name → desk index.
    var deskPins: [String: Int] = [:]
    var diagnosticsLog = DiagnosticsLog()
    let homePath: String
    var transcriptHints: [String: String] = [:]
    let usage: UsageEngine
    var usageSummary = UsageSummary.empty
    var lastSummaryAt: Date?
    var liveTranscripts: Set<TranscriptTailer.LiveSession> = []
    let deskStore: DeskStore
    var reducer: StateReducer
    var desks: DeskAllocator
    var health = SourceHealth()
    var continuation: AsyncStream<OfficeSnapshot>.Continuation?
    var tasks: [Task<Void, Never>] = []
    var lastSnapshot: OfficeSnapshot?
    var lastSavedDesks: [String: Int] = [:]
    let timeStore: OfficeTimeStore
    var timeLedger: OfficeTimeLedger
    var lastTimeSave: Date?

    public init(
        paths: Paths,
        environment: [String: String] = ProcessInfo.processInfo.environment,
        runner: any ProcessRunning = ProcessRunner(),
        liveness: any ProcessLivenessChecking = DarwinProcessLiveness(),
        config: StateReducer.Config = StateReducer.Config(),
        priceTableURL: URL? = nil,
        transcriptConfig: TranscriptTailer.Config = TranscriptTailer.Config(),
        enableIngest: Bool = true,
        prConfig: PRWatcher.Config? = PRWatcher.Config()
    ) {
        let cli = ClaudeCLILocator().locate(environment: environment, home: paths.homeDirectory)
        self.registry = RegistryWatcher(roots: paths.claudeRoots, scanner: RegistryScanner(liveness: liveness))
        self.poller = AgentsPoller(
            roots: paths.claudeRoots, executable: cli, runner: runner, environment: environment,
            homeDirectory: paths.homeDirectory)
        self.closer = SessionCloser(
            executable: cli, runner: runner, environment: environment, roots: paths.claudeRoots,
            homeDirectory: paths.homeDirectory)
        let usage = UsageEngine(
            appSupport: paths.appSupport, prices: PriceTable.load(bundled: priceTableURL, appSupport: paths.appSupport),
            window: transcriptConfig.window)
        self.usage = usage
        self.tailer = TranscriptTailer(
            roots: paths.claudeRoots, cursors: usage.initialCursors, config: transcriptConfig)
        self.ingest = enableIngest ? IngestServer(kaishaHome: paths.kaishaHome) : nil
        self.prWatcher = prConfig.map {
            PRWatcher(runner: runner, environment: environment, homeDirectory: paths.homeDirectory, config: $0)
        }
        self.limitsStore = PlanLimitsStore(appSupport: paths.appSupport)
        self.limits = limitsStore.load()
        self.limitsChecker = Self.makeLimitsChecker(paths: paths, cli: cli, environment: environment, runner: runner)
        self.homePath = paths.homeDirectory.path
        self.deskStore = DeskStore(appSupport: paths.appSupport)
        self.timeStore = OfficeTimeStore(appSupport: paths.appSupport)
        var timeLedger = timeStore.load()
        timeLedger.prune(now: Date(), calendar: .current)
        self.timeLedger = timeLedger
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
        if let prWatcher {
            let prEvents = await prWatcher.events()
            tasks.append(
                Task(priority: .utility) { [weak self] in
                    for await event in prEvents { await self?.handlePR(event) }
                })
        }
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
        startLimitsChecks()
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
        await prWatcher?.stop()
        ingest?.stop()
        await usage.flush(now: Date(), force: true)
        timeStore.save(timeLedger)
        continuation?.finish()
        continuation = nil
    }

    // MARK: Handlers

    func handleRegistry(_ scans: [RegistryScan]) async {
        let now = Date()
        health.registryLastScan = now
        health.missingRoots = scans.filter { !$0.rootExists }.map(\.rootId)
        reducer.applyRegistry(withoutLimitsChecks(scans), now: now)
        diagnosticsLog.record(.registry, kind: "scan \(scans.reduce(0) { $0 + $1.entries.count })", at: now)
        await updateLiveTranscripts()
        await poller.trigger()
        await publish(now: now)
    }

    func handleAgents(_ event: AgentsPoller.Event) async {
        let now = Date()
        switch event {
        case .snapshot(let snapshot):
            diagnosticsLog.record(.agents, kind: "poll \(snapshot.entries.count)", at: now)
            health.agentsLastSuccess = now
            health.agentsLastError = nil
            reducer.applyAgents(withoutLimitsChecks(snapshot), now: now)
        case .unavailable(_, let reason):
            health.agentsLastError = reason
        }
        await publish(now: now)
    }

    func handleTranscripts(_ batch: TranscriptTailer.Batch) async {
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

    func handleTick() async {
        let now = Date()
        var changed = reducer.tick(now: now)
        // Crossing the waiting-room threshold changes nothing in the reducer, so check it here.
        changed = changed || placement(of: reducer.orderedSessions, now: now) != lastPlacement
        recordOfficeTime(now: now)
        if lastSummaryAt.map({ now.timeIntervalSince($0) >= 60 }) ?? true {
            // Keeps "today" correct across midnight even when nothing new was read.
            let before = usageSummary
            await refreshUsageSummary(now: now)
            changed = changed || usageSummary != before
        }
        if changed { await publish(now: now) }
    }

    func refreshUsageSummary(now: Date) async {
        usageSummary = await usage.summary(now: now)
        lastSummaryAt = now
    }

    func updateLiveTranscripts() async {
        let live = Set(
            reducer.sessions.values.map {
                TranscriptTailer.LiveSession(
                    rootId: $0.rootId, sessionId: $0.id, transcriptPath: transcriptHints[$0.id])
            })
        guard live != liveTranscripts else { return }
        liveTranscripts = live
        await tailer.setLiveSessions(Array(live))
    }

    /// `force`: yield even if nothing but the time changed (a refresh, so the card's countdowns are current).
    func publish(now: Date, force: Bool = false) async {
        await poller.setFastMode(reducer.needsYouCount > 0)

        let ordered = reducer.orderedSessions
        await updatePRCandidates(ordered)
        // Waiting-room sessions get no desk; their old desk record stays so they can return to it.
        // Sessions removed from the waiting room aren't shown at all until they're active again.
        let placement = placement(of: ordered, now: now)
        lastPlacement = placement
        let preferred = Dictionary(
            ordered.compactMap { session in deskPins[session.name].map { (session.id, $0) } },
            uniquingKeysWith: { first, _ in first })
        let atWork = ordered.filter { !placement.waiting.contains($0.id) && !placement.removed.contains($0.id) }
        let assignment = desks.assign(
            zoned: atWork.map { ($0.id, DeskZones.zone(for: $0, now: now)) }, now: now, preferred: preferred,
            windowOrder: windowDeskOrder)
        var seated: [SessionState] = []
        var overflow: [SessionState] = []
        var waiting: [SessionState] = []
        for var session in ordered where !placement.removed.contains(session.id) {
            session.deskIndex = assignment[session.id].flatMap { $0 }
            session.usage = usageSummary.bySession[session.id]
            if case .rateLimited(nil) = session.activity, let resets = limits[session.rootId]?.exhaustedResetsAt {
                session.activity = .rateLimited(resetsAt: resets)
            }
            if placement.waiting.contains(session.id) {
                waiting.append(session)
            } else if session.deskIndex == nil {
                overflow.append(session)
            } else {
                seated.append(session)
            }
        }
        seated.sort { ($0.deskIndex ?? 0) < ($1.deskIndex ?? 0) }
        saveDesksIfNeeded(assignment)

        let snapshot = OfficeSnapshot(
            seated: seated, overflow: overflow, waitingRoom: WaitingRoom.ordered(waiting),
            removedFromWaitingRoom: placement.removed.count, needsYouCount: reducer.needsYouCount, health: health,
            usage: usageSummary,
            limits: limits[ClaudeRoot.defaultId] ?? limits.values.max { $0.capturedAt < $1.capturedAt },
            generatedAt: now)
        guard force || snapshot.withoutTimestamp != lastSnapshot?.withoutTimestamp else { return }
        lastSnapshot = snapshot
        continuation?.yield(snapshot)
    }

    func saveDesksIfNeeded(_ assignment: [String: Int?]) {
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
