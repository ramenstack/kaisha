import Foundation

/// Enhanced Mode (hooks, status line) and PR watcher handlers.
extension SessionPipeline {
    /// Hook and status line events (Enhanced Mode). Needs-you changes publish immediately.
    func handleIngest(_ events: [IngestEvent]) async {
        let now = Date()
        for event in events {
            switch event {
            case .hook(let hook):
                health.hooksLastEvent = now
                if let path = hook.transcriptPath { transcriptHints[hook.sessionId] = path }
                let target = Redactor.target(
                    tool: hook.toolName, hints: hook.tool, privacy: privacy, homeDirectory: homePath)
                reducer.applyHook(hook, target: target, now: now)
                diagnosticsLog.record(
                    .hook, kind: hook.name.rawValue, session: hook.sessionId, tool: hook.toolName, at: now)
                if let sent = hook.sentAt { diagnosticsLog.recordNotice(now.timeIntervalSince(sent)) }
            case .statusLine(let snapshot):
                health.statusLineLastEvent = now
                diagnosticsLog.record(.statusLine, kind: "status line", session: snapshot.sessionId, at: now)
                await applyStatusLine(snapshot, now: now)
            }
        }
        if let ingest { health.ingestInvalidFrames = ingest.stats.invalid }
        await poller.setRelaxed(health.hooksLastEvent.map { now.timeIntervalSince($0) < 600 } ?? false)
        await updateLiveTranscripts()
        await publish(now: now)
    }
    func applyStatusLine(_ snapshot: StatusLineSnapshot, now: Date) async {
        await prWatcher?.applyStatusLine(sessionId: snapshot.sessionId, pr: snapshot.pr)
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
    func handlePR(_ event: PRWatcher.Event) async {
        let now = Date()
        switch event {
        case .status(let id, let pr):
            reducer.applyPR(sessionId: id, pr, now: now)
            diagnosticsLog.record(.github, kind: pr.map { "PR \($0.ci.rawValue)" } ?? "no PR", session: id, at: now)
        case .merged(let id, _): reducer.applyPRMerged(sessionId: id, now: now)
        case .health(let status): health.github = status
        }
        await publish(now: now)
    }
    /// Sessions with a branch are PR candidates; idle ones get their PR refreshed.
    func updatePRCandidates(_ sessions: [SessionState]) async {
        guard let prWatcher else { return }
        let candidates = sessions.compactMap { session -> PRWatcher.Candidate? in
            guard let branch = session.gitBranch, !session.cwd.isEmpty else { return nil }
            let idle: Bool =
                switch session.activity {
                case .idle, .napping, .waitingOnPR, .done: true
                default: false
                }
            return PRWatcher.Candidate(sessionId: session.id, cwd: session.cwd, branch: branch, isIdle: idle)
        }
        guard candidates != prCandidates else { return }
        prCandidates = candidates
        await prWatcher.update(candidates)
    }
    /// Pin Desk (FR-24): sessions with these names take these desks when free.
    public func setDeskPins(_ pins: [String: Int]) async {
        deskPins = pins
        await publish(now: Date())
    }

    /// Settings → nap threshold (FR-28).
    public func setNapThreshold(minutes: Int) async {
        reducer.config.napAfter = TimeInterval(min(240, max(1, minutes)) * 60)
        reducer.tick(now: Date())
        await publish(now: Date())
    }

    /// Settings → Office: quiet hours before the waiting room (0 turns it off), and hours in the
    /// waiting room before a session is removed from it (0 keeps it) (FR-32).
    public func setWaitingRoom(hours: Int, removeAfterHours: Int = WaitingRoom.defaultRemoveHours) async {
        waitingRoomAfter = WaitingRoom.threshold(hours: hours)
        waitingRoomRemoveAfter = WaitingRoom.removeThreshold(hours: removeAfterHours)
        await publish(now: Date())
    }

    /// Desk indices nearest the windows first, from the app's office layout (FR-33).
    public func setWindowDeskOrder(_ order: [Int]) async {
        windowDeskOrder = DeskAllocator.completeOrder(order, deskCount: desks.deskCount)
        await publish(now: Date())
    }

    /// Everything the Diagnostics window shows (FR-29).
    public func diagnostics() -> DiagnosticsSnapshot {
        DiagnosticsSnapshot(
            health: health, log: diagnosticsLog, ingest: ingest?.stats, sessions: reducer.orderedSessions,
            generatedAt: Date())
    }

    public func setPrivacy(_ privacy: ToolTargetPrivacy) {
        self.privacy = privacy
    }
}
