import Foundation

/// Plan-limit checks (ADR-0007, FR-14): a small headless Claude request when no status line keeps the
/// Time Card fresh, because desktop-app sessions never run it.
extension SessionPipeline {
    /// Settings → Time card → "Check plan limits". Turning it on checks right away if nothing is fresh.
    public func setLimitsCheckEnabled(_ enabled: Bool) async {
        limitsSchedule.setEnabled(enabled)
        health.limitsCheck = limitsSchedule.status
        if enabled {
            await checkLimitsIfDue(requested: true)
        }
        await publish(now: Date())
    }

    /// You opened the menu: check if the reading is older than 5 minutes (and checks are on).
    public func requestLimitsCheck() async {
        await checkLimitsIfDue(requested: true)
    }

    func checkLimitsIfDue(requested: Bool) async {
        guard let limitsChecker else { return }
        let now = Date()
        let rootId = limitsChecker.rootId
        let active = reducer.sessions.values.contains {
            $0.isActive(within: LimitsCheckSchedule.activeWindow, now: now) && !isLimitsCheck(cwd: $0.cwd)
        }
        guard limitsSchedule.shouldCheck(now: now, latest: limits[rootId], sessionActive: active, requested: requested)
        else { return }
        limitsSchedule.begin(now: now)
        health.limitsCheck = limitsSchedule.status
        await publish(now: now)

        let outcome = await limitsChecker.check(now: now)
        let done = Date()
        switch outcome {
        case .limits(var reading):
            reading.capturedAt = done
            // A status line that arrived during the check is at least as fresh: it wins.
            if (limits[rootId]?.capturedAt ?? .distantPast) < now {
                limits[rootId] = reading
                limitsStore.save(limits)
            }
            limitsSchedule.finish(error: nil)
            diagnosticsLog.record(.limitsCheck, kind: "limits read", at: done)
        case .failed(let reason):
            limitsSchedule.finish(error: reason)
            diagnosticsLog.record(.limitsCheck, kind: "check failed", at: done)
            Log.usage.notice("Plan-limit check failed: \(reason, privacy: .public)")
        }
        health.limitsCheck = limitsSchedule.status
        await publish(now: done)
    }

    /// Every minute: a check if one is due (`LimitsCheckSchedule`).
    func startLimitsChecks() {
        tasks.append(
            Task(priority: .utility) { [weak self] in
                while !Task.isCancelled {
                    try? await Task.sleep(for: .seconds(60))
                    await self?.checkLimitsIfDue(requested: false)
                }
            })
    }

    /// Whether a session runs in the checks' own folder (Kaisha's request, not yours).
    nonisolated func isLimitsCheck(cwd: String?) -> Bool {
        guard let cwd, !cwd.isEmpty, let limitsChecker else { return false }
        return limitsChecker.workDirectoryPaths.contains(URL(fileURLWithPath: cwd).standardizedFileURL.path)
    }

    /// Registry scans without the checks' own sessions, should Claude Code register them while they run.
    nonisolated func withoutLimitsChecks(_ scans: [RegistryScan]) -> [RegistryScan] {
        scans.map {
            RegistryScan(
                rootId: $0.rootId, rootExists: $0.rootExists, entries: $0.entries.filter { !isLimitsCheck(cwd: $0.cwd) }
            )
        }
    }

    nonisolated func withoutLimitsChecks(_ snapshot: AgentsSnapshot) -> AgentsSnapshot {
        AgentsSnapshot(
            rootId: snapshot.rootId, entries: snapshot.entries.filter { !isLimitsCheck(cwd: $0.cwd) },
            capturedAt: snapshot.capturedAt)
    }

    /// Checks run against the standard `~/.claude` with the `claude` Kaisha found. With another root
    /// (a test's `KAISHA_CLAUDE_ROOT`), or in an app hosting XCTest (which reads the real defaults),
    /// they run only with `KAISHA_LIMITS_CHECK_BIN`, a stand-in, so a test or dev run never sends a real
    /// request. The stand-in never replaces the real CLI otherwise.
    static func makeLimitsChecker(
        paths: Paths, cli: URL?, environment: [String: String], runner: any ProcessRunning
    ) -> PlanLimitsChecker? {
        let workDirectory = paths.appSupport.appending(path: "limits-check", directoryHint: .isDirectory)
        guard let root = paths.claudeRoots.first(where: { $0.id == ClaudeRoot.defaultId }) ?? paths.claudeRoots.first
        else { return nil }
        let standardRoot = paths.homeDirectory.appending(path: ".claude", directoryHint: .isDirectory)
        let isStandard = root.path.standardizedFileURL.path == standardRoot.standardizedFileURL.path
        let underTest = environment["XCTestConfigurationFilePath"] != nil
        let standIn = environment["KAISHA_LIMITS_CHECK_BIN"].flatMap { $0.isEmpty ? nil : URL(fileURLWithPath: $0) }
        let real = isStandard && !underTest
        let executable = real ? cli : standIn
        let reason =
            real
            ? "Claude Code wasn't found"
            : underTest ? "Checks don't run in tests" : "Checks run only for your standard Claude folder"
        return PlanLimitsChecker(
            executable: executable, unavailableReason: reason, root: root, runner: runner, environment: environment,
            homeDirectory: paths.homeDirectory, workDirectory: workDirectory)
    }
}
