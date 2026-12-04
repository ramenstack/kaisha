import KaishaCore
import Observation
import SwiftUI

/// The single source of UI state: the latest `OfficeSnapshot` from the Core pipeline.
@MainActor
@Observable
final class Store {
    private(set) var snapshot: OfficeSnapshot = .empty {
        didSet { updateNeedsYouCount() }
    }
    /// The menu bar badge reads only this, so the status item (which macOS re-renders for every
    /// menu bar on every display) redraws when the count changes — not on every activity change —
    /// and at most every `badgeInterval` (the first change shows at once; a burst settles once).
    private(set) var needsYouCount = 0
    @ObservationIgnored private var badgeUpdatedAt = Date.distantPast
    @ObservationIgnored private var badgePending: Task<Void, Never>?
    static let badgeInterval: TimeInterval = 0.25
    /// Whether Kaisha's hooks and status line are installed (drives the time card's call to action).
    private(set) var enhancedModeInstalled = false

    /// The time card for the current snapshot (FR-14). Plan limits come from terminal sessions'
    /// status lines or from limit checks (ADR-0007); with neither, the card offers the way to get them.
    /// A terminal session counts only if it was active in the last hour: one idle for days won't reply.
    var timeCard: TimeCard {
        let now = snapshot.generatedAt
        return TimeCard.make(
            limits: snapshot.limits, enhancedModeOn: enhancedModeInstalled,
            terminalSessionOpen: snapshot.allSessions.contains {
                $0.runsStatusLine && $0.isActive(within: LimitsCheckSchedule.activeWindow, now: now)
            },
            check: snapshot.health.limitsCheck, now: now)
    }
    /// Name of the simulator timeline being replayed instead of live sessions (FR-30).
    private(set) var simulating: String?
    let paths: Paths

    enum Keys {
        static let napMinutes = "office.napMinutes"
        /// Quiet hours before the waiting room (FR-32); 0 = off.
        static let waitingRoomHours = "office.waitingRoomHours"
        /// Hours in the waiting room before a session is removed from it (FR-32); 0 = never.
        static let waitingRoomRemoveHours = "office.waitingRoomRemoveHours"
        static let privacy = "office.toolTargetPrivacy"
        /// Settings → Time card → "Check plan limits with a small Claude request" (ADR-0007); off by default.
        static let limitsCheck = "limits.checkEnabled"
    }

    @ObservationIgnored private var pipeline: SessionPipeline?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private let widgetWriter = WidgetSnapshotWriter()
    @ObservationIgnored private lazy var limitAlerts = LimitAlerts(appSupport: paths.appSupport)
    @ObservationIgnored let alerts = AlertCenter()

    init(paths: Paths = .resolve()) {
        self.paths = paths
    }

    private func updateNeedsYouCount() {
        guard badgePending == nil, needsYouCount != snapshot.needsYouCount else { return }
        let wait = Self.badgeInterval - Date().timeIntervalSince(badgeUpdatedAt)
        guard wait > 0 else {
            needsYouCount = snapshot.needsYouCount
            badgeUpdatedAt = Date()
            return
        }
        badgePending = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard let self else { return }
            self.badgePending = nil
            self.badgeUpdatedAt = Date()
            if self.needsYouCount != self.snapshot.needsYouCount { self.needsYouCount = self.snapshot.needsYouCount }
        }
    }

    @ObservationIgnored private var deskPins: [String: Int] = [:]

    /// Pin Desk (FR-24), forwarded to the pipeline (applied on start if it isn't running yet).
    func setDeskPins(_ pins: [String: Int]) {
        deskPins = pins
        guard let pipeline else { return }
        Task { await pipeline.setDeskPins(pins) }
    }

    func refreshEnhancedMode() {
        let installer = EnhancedModeInstaller(locations: .init(paths: paths, bundle: .main))
        let bundleVersion = Int(Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") ?? 0
        Task {
            let installed = await Task.detached {
                // After an app update, keep ~/.kaisha/bin's bridge and status line wrapper current.
                // Release builds only: a Debug build must never swap in a work-in-progress bridge.
                #if !DEBUG
                    do {
                        try installer.refreshHelpers(bundleVersion: bundleVersion)
                    } catch {
                        Log.installer.error(
                            "Refreshing helpers failed: \(String(describing: error), privacy: .private)")
                    }
                #endif
                return installer.status().inspection?.isFullyInstalled ?? false
            }.value
            enhancedModeInstalled = installed
        }
    }

    /// Settings → nap threshold, waiting room and tool-detail privacy, applied now and on every start.
    func applyOfficeSettings() {
        guard let pipeline else { return }
        let minutes = UserDefaults.standard.object(forKey: Keys.napMinutes) as? Int ?? 15
        let waitingHours =
            UserDefaults.standard.object(forKey: Keys.waitingRoomHours) as? Int ?? WaitingRoom.defaultHours
        let removeHours =
            UserDefaults.standard.object(forKey: Keys.waitingRoomRemoveHours) as? Int
            ?? WaitingRoom.defaultRemoveHours
        let privacy =
            UserDefaults.standard.string(forKey: Keys.privacy).flatMap(ToolTargetPrivacy.init(rawValue:))
            ?? .redacted
        let limitsCheck = UserDefaults.standard.bool(forKey: Keys.limitsCheck)
        Task {
            await pipeline.setLimitsCheckEnabled(limitsCheck)
            await pipeline.setPrivacy(privacy)
            await pipeline.setNapThreshold(minutes: minutes)
            await pipeline.setWaitingRoom(hours: waitingHours, removeAfterHours: removeHours)
        }
    }

    /// Settings → Time card, or the card's own button: plan-limit checks on or off (ADR-0007).
    func setLimitsCheck(enabled: Bool) {
        UserDefaults.standard.set(enabled, forKey: Keys.limitsCheck)
        guard let pipeline else { return }
        Task { await pipeline.setLimitsCheckEnabled(enabled) }
    }

    /// The menu opened: a check if they're on and the reading is older than 5 minutes.
    func requestLimitsCheck() {
        guard let pipeline, simulating == nil else { return }
        Task { await pipeline.requestLimitsCheck() }
    }

    /// The Time Card's refresh button: Enhanced Mode's state and the local sources re-read now, and a
    /// limit check only if 15 minutes have passed since the last one or the freshest reading
    /// (`SessionPipeline.refreshLimits`). Nothing runs while the simulator replays.
    func refreshTimeCard() {
        guard let pipeline, simulating == nil else { return }
        refreshEnhancedMode()
        Task { await pipeline.refreshLimits() }
    }

    /// Today's office report; nil while the simulator runs (it covers live sessions only).
    func officeReport() async -> OfficeReport? {
        guard let pipeline, simulating == nil else { return nil }
        return await pipeline.officeReport()
    }

    /// Close Session (FR-31): background sessions only, through the pipeline. Nothing runs while
    /// the simulator is replaying (its sessions aren't real).
    func closeSession(_ id: String, confirmed: SessionCloser.Command) async -> SessionCloser.Outcome {
        guard let pipeline, simulating == nil else { return .notClosable }
        return await pipeline.closeSession(id: id, confirmed: confirmed)
    }

    func diagnostics() async -> DiagnosticsSnapshot? {
        guard let pipeline else { return nil }
        return await pipeline.diagnostics()
    }

    func start() {
        guard task == nil else { return }
        refreshEnhancedMode()
        let pipeline = SessionPipeline(
            paths: paths, priceTableURL: Bundle.main.url(forResource: "PriceTable", withExtension: "json"))
        self.pipeline = pipeline
        let pins = deskPins
        task = Task { [weak self] in
            let stream = await pipeline.snapshots()
            if !pins.isEmpty { await pipeline.setDeskPins(pins) }
            await pipeline.setWindowDeskOrder(OfficeLayout.desksByWindowDistance)
            self?.applyOfficeSettings()
            for await snapshot in stream {
                self?.apply(snapshot)
            }
        }
    }

    // MARK: Simulator (FR-30)

    /// Replays a timeline instead of live sessions. Nothing is written to the widget and no
    /// alerts fire while simulating.
    func startSimulation(_ timeline: SimulatorTimeline) {
        task?.cancel()
        task = nil
        let pipeline = self.pipeline
        self.pipeline = nil
        Task { await pipeline?.stop() }
        simulating = timeline.name
        let started = Date()
        task = Task { [weak self] in
            while !Task.isCancelled {
                let now = Date()
                self?.snapshot = timeline.snapshot(at: now.timeIntervalSince(started), now: now)
                try? await Task.sleep(for: .milliseconds(500))
            }
        }
    }

    /// Back to live sessions.
    func stopSimulation() {
        guard simulating != nil else { return }
        task?.cancel()
        task = nil
        simulating = nil
        snapshot = .empty
        start()
    }

    private func apply(_ snapshot: OfficeSnapshot) {
        guard simulating == nil else { return }
        self.snapshot = snapshot
        if PerfTrace.isEnabled {
            for session in snapshot.allSessions {
                PerfTrace.activity("snapshot", session: session.id, code: session.activity.code)
            }
        }
        widgetWriter.write(snapshot)
        limitAlerts.evaluate(snapshot.limits)
        alerts.process(snapshot)
        #if DEBUG
            writeDebugState(snapshot)
        #endif
    }

    #if DEBUG
        /// Debug builds only: dumps labels and states (never paths or targets) to
        /// `<appSupport>/debug-state.json` so the office can be verified from a shell.
        private func writeDebugState(_ snapshot: OfficeSnapshot) {
            let sessions = snapshot.allSessions.map { session -> [String: String] in
                let cache = session.promptCache
                let cacheExpiresAt = cache.map { String(Int($0.expiresAt.timeIntervalSince1970)) } ?? "-"
                return [
                    "name": session.name,
                    "activity": session.activity.code,
                    "desk": snapshot.waitingRoom.contains { $0.id == session.id }
                        ? "waiting" : session.deskIndex.map(String.init) ?? "overflow",
                    "entrypoint": session.hostLabel,
                    "hasBranch": session.gitBranch != nil ? "yes" : "no",
                    "model": session.model ?? "-",
                    "tokens": String(session.usage?.totals.tokens.total ?? 0),
                    "costUSD": "\(session.usage?.displayCostUSD ?? 0)",
                    "cacheTTL": cache.map { String(Int($0.ttl)) } ?? "-",
                    "cacheExpiresAt": cacheExpiresAt,
                    "pr": session.pr.map { "#\($0.number) ci=\($0.ci.rawValue) review=\($0.review.rawValue)" } ?? "-",
                    "label": session.activity.label,
                ]
            }
            let usage = snapshot.usage
            let state: [String: Any] = [
                "generatedAt": ISO8601DateFormatter().string(from: snapshot.generatedAt),
                "needsYou": snapshot.needsYouCount,
                "sessions": sessions,
                "github": String(describing: snapshot.health.github),
                "ingestListening": snapshot.health.ingestListening,
                "timeCard": String(describing: timeCard.state),
                "limits": snapshot.limits.map {
                    "5h \($0.fiveHour?.usedPercentage ?? -1) / 7d \($0.sevenDay?.usedPercentage ?? -1)"
                } ?? "-",
                "limitsSource": snapshot.limits?.source.rawValue ?? "-",
                "limitsCheck": [
                    "enabled": snapshot.health.limitsCheck.enabled,
                    "running": snapshot.health.limitsCheck.running,
                    "lastError": snapshot.health.limitsCheck.lastError ?? "-",
                ],
                "usage": [
                    "complete": usage.isComplete,
                    "backlogBytes": snapshot.health.transcriptBacklogBytes,
                    "todayTokens": usage.today.tokens.total,
                    "todayCostUSD": "\(usage.today.costUSD)",
                    "weekTokens": usage.last7Days.tokens.total,
                    "weekCostUSD": "\(usage.last7Days.costUSD)",
                    "models": usage.byModel.map { "\($0.model): \($0.totals.costUSD)" },
                ],
            ]
            guard let data = try? JSONSerialization.data(withJSONObject: state, options: [.prettyPrinted, .sortedKeys])
            else { return }
            try? SecureFile.write(data, to: paths.appSupport.appending(path: "debug-state.json"))
        }
    #endif
}
