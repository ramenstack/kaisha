import Foundation

/// Pure reducer that merges registry and `claude agents` signals into one `Activity`
/// per session, applying precedence, freshness and transient states (PRD §9.4, FR-4).
public struct StateReducer: Sendable {
    public struct Config: Sendable, Equatable {
        public var agentsFreshness: TimeInterval = 15
        public var doneDuration: TimeInterval = 4
        public var arrivingDuration: TimeInterval = 2.5
        public var leavingDuration: TimeInterval = 2.5
        public var napAfter: TimeInterval = 15 * 60
        /// Hook signals win while younger than this (PRD §9.4 freshness: hooks 120 s).
        public var hooksFreshness: TimeInterval = 120
        /// A tier-0 observation must be this much newer than a hook to contradict it.
        public var hookGrace: TimeInterval = 3
        /// A transcript's in-flight tool refines "thinking" for at most this long.
        public var transcriptToolMaxAge: TimeInterval = 10 * 60

        public init() {}
    }

    public var config: Config
    public internal(set) var sessions: [String: SessionState] = [:]
    var loadedRoots: Set<String> = []
    /// Hooks that arrived before their session was discovered (applied on discovery if fresh).
    var pendingHooks: [String: PendingHook] = [:]

    public init(config: Config = Config()) {
        self.config = config
    }

    // MARK: Inputs

    /// Applies a full registry scan of every root. Returns whether anything visible changed.
    @discardableResult
    public mutating func applyRegistry(_ scans: [RegistryScan], now: Date) -> Bool {
        let before = sessions
        for scan in scans {
            let isInitial = !loadedRoots.contains(scan.rootId)
            let liveIds = Set(scan.entries.map(\.sessionId))

            for entry in scan.entries {
                var session =
                    sessions[entry.sessionId]
                    ?? newSession(
                        SessionSeed(
                            id: entry.sessionId, rootId: scan.rootId, name: entry.name, cwd: entry.cwd,
                            entrypoint: entry.entrypoint),
                        arriving: !isInitial, now: now)
                let previousStatus = session.registryStatus
                session.pid = entry.pid
                session.name = entry.name ?? session.name
                session.cwd = entry.cwd
                session.entrypoint = entry.entrypoint
                // `claude agents` (documented) decides background vs interactive while it lists the session.
                if !session.inAgents { session.kind = entry.kind?.lowercased() ?? session.kind }
                session.tmux = entry.tmux
                session.hostSessionId = entry.hostSessionId ?? session.hostSessionId
                session.startedAt = entry.startedAt ?? session.startedAt
                session.inRegistry = true
                session.registryStatus = entry.status
                session.registryStatusAt = entry.statusUpdatedAt
                session.registryActivity = ActivityClassifier.activity(forRegistry: entry.status)

                if let previousStatus, previousStatus != entry.status {
                    session.registryChangedAt = now
                    // The registry is newer than the last agents poll; drop agents' opinion until it re-polls.
                    session.agentsActivity = nil
                    session.agentsAt = nil
                    if previousStatus == .busy && entry.status == .idle {
                        session.transient = .done
                        session.transientUntil = now.addingTimeInterval(config.doneDuration)
                    }
                }
                sessions[entry.sessionId] = session
            }

            for id in sessions.keys where sessions[id]?.rootId == scan.rootId && !liveIds.contains(id) {
                sessions[id]?.inRegistry = false
                sessions[id]?.registryActivity = nil
            }
            loadedRoots.insert(scan.rootId)
        }
        recomputeAll(now: now)
        return sessions != before
    }

    /// Applies one root's `claude agents --json` snapshot.
    @discardableResult
    public mutating func applyAgents(_ snapshot: AgentsSnapshot, now: Date) -> Bool {
        let before = sessions
        let isInitial = !loadedRoots.contains(snapshot.rootId)
        let listed = Set(snapshot.entries.map(\.sessionId))

        for entry in snapshot.entries {
            var session =
                sessions[entry.sessionId]
                ?? newSession(
                    SessionSeed(
                        id: entry.sessionId, rootId: snapshot.rootId, name: entry.name, cwd: entry.cwd ?? "",
                        entrypoint: .other(entry.kind ?? "background")),
                    arriving: !isInitial, now: now)
            session.inAgents = true
            session.agentsActivity = ActivityClassifier.activity(forAgent: entry)
            session.agentsAt = snapshot.capturedAt
            session.waitingFor = entry.waitingFor
            session.kind = entry.kind ?? session.kind
            session.agentId = entry.id
            session.agentState = entry.state
            if session.pid == nil { session.pid = entry.pid }
            if let name = entry.name, !session.inRegistry { session.name = name }
            if let cwd = entry.cwd, session.cwd.isEmpty { session.cwd = cwd }
            sessions[entry.sessionId] = session
        }

        for id in sessions.keys where sessions[id]?.rootId == snapshot.rootId && !listed.contains(id) {
            sessions[id]?.inAgents = false
            sessions[id]?.agentsActivity = nil
            sessions[id]?.agentsAt = nil
            sessions[id]?.waitingFor = nil
            // No longer listed: its short id may be stale, so it can't be closed any more.
            sessions[id]?.agentId = nil
            sessions[id]?.agentState = nil
        }
        loadedRoots.insert(snapshot.rootId)
        recomputeAll(now: now)
        return sessions != before
    }

    /// Applies transcript info (branch, model, in-flight tool, prompt cache) for known sessions.
    @discardableResult
    public mutating func applyTranscript(_ infos: [TranscriptSessionInfo], now: Date) -> Bool {
        let before = sessions
        for info in infos {
            guard var session = sessions[info.sessionId] else { continue }
            session.gitBranch = info.gitBranch ?? session.gitBranch
            session.model = info.model ?? session.model
            session.promptCache = info.promptCache ?? session.promptCache
            session.transcriptActivity = info.inFlightTool.flatMap { ActivityClassifier.activity(forTool: $0) }
            session.transcriptAt = session.transcriptActivity == nil ? nil : (info.inFlightSince ?? now)
            sessions[info.sessionId] = session
        }
        recomputeAll(now: now)
        return sessions != before
    }

    /// Advances time: expires transients and stale signals, starts naps, removes departed sessions.
    @discardableResult
    public mutating func tick(now: Date) -> Bool {
        let before = sessions
        for (id, session) in sessions
        where session.activity == .leaving && (session.transientUntil.map { now >= $0 } ?? true) {
            sessions[id] = nil
        }
        recomputeAll(now: now)
        return sessions != before
    }

    // MARK: Outputs

    /// Sessions ordered by start time, then id.
    public var orderedSessions: [SessionState] {
        sessions.values.sorted {
            ($0.startedAt ?? .distantFuture, $0.id) < ($1.startedAt ?? .distantFuture, $1.id)
        }
    }

    public var needsYouCount: Int {
        sessions.values.count { $0.activity.needsYou }
    }

    // MARK: Internals

    struct SessionSeed {
        let id: String
        let rootId: String
        let name: String?
        let cwd: String
        let entrypoint: Entrypoint
    }

    func newSession(_ seed: SessionSeed, arriving: Bool, now: Date) -> SessionState {
        var session = SessionState(
            id: seed.id, rootId: seed.rootId, name: seed.name ?? "Session \(seed.id.prefix(4))", cwd: seed.cwd,
            entrypoint: seed.entrypoint, activity: .unknown, now: now)
        if arriving {
            session.transient = .arriving
            session.transientUntil = now.addingTimeInterval(config.arrivingDuration)
        }
        if let pending = pendingHooks[seed.id], now.timeIntervalSince(pending.at) <= config.hooksFreshness {
            applyEffect(of: pending.event, target: pending.target, to: &session, at: pending.at)
        }
        return session
    }

    mutating func recomputeAll(now: Date) {
        for id in sessions.keys {
            guard var session = sessions[id] else { continue }
            recompute(&session, now: now)
            sessions[id] = session
        }
    }

    func recompute(_ session: inout SessionState, now: Date) {
        if session.activity == .leaving { return }

        if session.hookEnded || (!session.inRegistry && !session.inAgents) {
            session.transient = nil
            session.transientUntil = now.addingTimeInterval(config.leavingDuration)
            setActivity(.leaving, on: &session, now: now)
            return
        }

        if let at = session.agentsAt, now.timeIntervalSince(at) > config.agentsFreshness {
            session.agentsActivity = nil
            session.agentsAt = nil
        }

        let candidates = [session.agentsActivity, session.registryActivity].compactMap { $0 }
        let tierZero = candidates.max { $0.precedence < $1.precedence } ?? .unknown
        var base = mergeHook(into: tierZero, session: &session, now: now)
        if session.subagentCount > 0, base == .thinking || base == .delegating(count: 1) {
            base = .delegating(count: session.subagentCount)
        }

        // Best-effort tier 0: a transcript's in-flight tool says what "busy" means (hooks know better).
        if base == .thinking, session.hookActivity == nil, let tool = session.transcriptActivity,
            let at = session.transcriptAt,
            now.timeIntervalSince(at) <= config.transcriptToolMaxAge
        {
            base = tool
        }

        if base == .idle {
            let since = session.idleSince ?? now
            session.idleSince = since
            if now.timeIntervalSince(since) >= config.napAfter { base = .napping }
            session.idleStartedAt = Self.idleStart(seen: since, session: session, now: now)
        } else {
            session.idleSince = nil
            session.idleStartedAt = nil
        }

        // Idle with an open PR → waiting on it (PRD §9.4: registry idle → waitingOnPR).
        if base == .idle || base == .napping, let pr = session.pr { base = .waitingOnPR(pr) }

        if let transient = session.transient, let until = session.transientUntil {
            if now < until, base.precedence <= Activity.thinking.precedence || base == .unknown {
                base = transient
            } else if now >= until {
                session.transient = nil
                session.transientUntil = nil
            }
        }

        setActivity(base, on: &session, now: now)
    }

    /// The earliest credible "went idle" time: Claude Code's registry status time while the registry
    /// says idle (never a time in the future), else when Kaisha first saw the session idle.
    static func idleStart(seen: Date, session: SessionState, now: Date) -> Date {
        guard session.registryStatus == .idle, let reported = session.registryStatusAt, reported <= now else {
            return seen
        }
        return min(seen, reported)
    }

    func setActivity(_ activity: Activity, on session: inout SessionState, now: Date) {
        guard session.activity != activity else { return }
        session.activity = activity
        session.activitySince = now
    }
}
