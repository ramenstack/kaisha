import Foundation

/// A hook that arrived before its session was discovered.
struct PendingHook: Sendable, Equatable {
    var event: HookEvent
    var target: String?
    var at: Date
}

/// Tier-1 (Enhanced Mode) signals: hook events and status line snapshots (PRD §9.4).
extension StateReducer {
    /// Applies one hook event. Returns whether anything visible changed.
    @discardableResult
    public mutating func applyHook(_ event: HookEvent, target: String?, now: Date) -> Bool {
        guard var session = sessions[event.sessionId] else {
            pendingHooks[event.sessionId] = PendingHook(event: event, target: target, at: now)
            pendingHooks = pendingHooks.filter { now.timeIntervalSince($0.value.at) <= config.hooksFreshness }
            return false
        }
        let before = session
        applyEffect(of: event, target: target, to: &session, at: now)
        recompute(&session, now: now)
        sessions[event.sessionId] = session
        return session != before
    }

    /// Applies status line details for a known session (context %, model name).
    @discardableResult
    public mutating func applyStatusLine(_ snapshot: StatusLineSnapshot, now: Date) -> Bool {
        guard var session = sessions[snapshot.sessionId] else { return false }
        let before = session
        session.contextPercentage = snapshot.contextUsedPercentage ?? session.contextPercentage
        session.modelDisplayName = snapshot.modelDisplayName ?? session.modelDisplayName
        sessions[snapshot.sessionId] = session
        return session != before
    }

    /// The PR watcher's latest view of a session's PR (nil: none open).
    @discardableResult
    public mutating func applyPR(sessionId: String, _ pr: PRStatus?, now: Date) -> Bool {
        guard var session = sessions[sessionId], session.pr != pr else { return false }
        session.pr = pr
        recompute(&session, now: now)
        sessions[sessionId] = session
        return true
    }

    /// The session's PR merged: clear it and bow (FR-12).
    @discardableResult
    public mutating func applyPRMerged(sessionId: String, now: Date) -> Bool {
        guard var session = sessions[sessionId] else { return false }
        session.pr = nil
        session.transient = .done
        session.transientUntil = now.addingTimeInterval(config.doneDuration)
        recompute(&session, now: now)
        sessions[sessionId] = session
        return true
    }

    func applyEffect(of event: HookEvent, target: String?, to session: inout SessionState, at now: Date) {
        switch ActivityClassifier.effect(of: event, target: target) {
        case .activity(let activity):
            var next = activity
            // A permission_prompt notification repeats a PermissionRequest; keep its tool name.
            if case .needsPermission(nil) = activity, case .needsPermission(let tool?)? = session.hookActivity {
                next = .needsPermission(tool: tool)
            }
            session.hookActivity = next
            session.hookAt = now
            session.toolTarget = next.isToolWork || next.needsYou ? target : nil
        case .done:
            session.hookActivity = .idle
            session.hookAt = now
            session.toolTarget = nil
            session.subagentCount = 0
            session.transient = .done
            session.transientUntil = now.addingTimeInterval(config.doneDuration)
        case .arrived:
            session.hookActivity = .idle
            session.hookAt = now
        case .ended:
            session.hookEnded = true
        case .subagent(let delta):
            session.subagentCount = max(0, session.subagentCount + delta)
            if session.hookActivity != nil { session.hookAt = now }
        case .none:
            break
        }
    }

    /// Hook activity wins while fresh, unless a newer tier-0 observation contradicts it
    /// (e.g. a denied permission prompt: no hook says so, but `claude agents` no longer shows
    /// the session waiting). Needs-you from either tier is never hidden.
    func mergeHook(into tierZero: Activity, session: inout SessionState, now: Date) -> Activity {
        guard let hook = session.hookActivity, let at = session.hookAt else { return tierZero }
        let contradicted =
            tierZeroIsNewer(than: at, session: session) && !Self.compatible(hook: hook, tierZero: tierZero)
        if now.timeIntervalSince(at) > config.hooksFreshness || contradicted {
            session.hookActivity = nil
            session.hookAt = nil
            session.toolTarget = nil
            return tierZero
        }
        if hook.needsYou || tierZero.needsYou {
            return hook.precedence >= tierZero.precedence ? hook : tierZero
        }
        return hook
    }

    private func tierZeroIsNewer(than hookAt: Date, session: SessionState) -> Bool {
        let threshold = hookAt.addingTimeInterval(config.hookGrace)
        return (session.agentsAt.map { $0 > threshold } ?? false)
            || (session.registryChangedAt.map { $0 > threshold } ?? false)
    }

    /// Whether a tier-0 reading is consistent with what the last hook said.
    static func compatible(hook: Activity, tierZero: Activity) -> Bool {
        let busy = tierZero == .thinking || tierZero.isToolWork || tierZero == .compacting
        let idle = tierZero == .idle || tierZero == .napping
        switch hook {
        case .needsPermission, .needsAnswer: return tierZero.needsYou || tierZero == .unknown
        case .thinking, .coding, .running, .reading, .delegating, .compacting: return !idle
        case .idle, .napping, .done, .rateLimited, .error: return !busy
        default: return true
        }
    }
}

extension Activity {
    /// coding / running / reading / delegating.
    public var isToolWork: Bool {
        switch self {
        case .coding, .running, .reading, .delegating: true
        default: false
        }
    }
}
