import Foundation

/// Finds and follows the open pull request for idle sessions' branches (FR-12, FR-13), using the
/// user's own `gh` (Kaisha never reads GitHub tokens). The status line's `pr` (Enhanced Mode)
/// seeds the PR number; otherwise `gh pr list --head <branch>` looks it up. While a session is
/// idle its PR is refreshed every 60 s, with at most one `gh` call per 10 s overall.
public actor PRWatcher {
    public struct Candidate: Sendable, Hashable {
        public var sessionId: String
        public var cwd: String
        public var branch: String
        public var isIdle: Bool

        public init(sessionId: String, cwd: String, branch: String, isIdle: Bool) {
            self.sessionId = sessionId
            self.cwd = cwd
            self.branch = branch
            self.isIdle = isIdle
        }
    }

    public enum Health: Sendable, Equatable {
        case notChecked
        case ok
        case ghMissing
        case unauthenticated
        case failing(String)
    }

    public enum Event: Sendable, Equatable {
        case status(sessionId: String, PRStatus?)
        case merged(sessionId: String, number: Int)
        case health(Health)
    }

    public struct Config: Sendable {
        public var minCallInterval: TimeInterval = 10
        public var refreshInterval: TimeInterval = 60
        public var lookupInterval: TimeInterval = 300
        public var authBackoff: TimeInterval = 600
        public var tick: Duration = .seconds(2)

        public init() {}
    }

    private struct Tracked {
        var candidate: Candidate
        var number: Int?
        var statusLineReview: PRStatus.Review?
        var lastLookup: Date?
        var lastView: Date?
        var status: PRStatus?
    }

    private enum Job {
        case lookup(String)
        case view(String, Int)
    }

    private let gh: URL?
    private let runner: any ProcessRunning
    private let environment: [String: String]
    private let config: Config
    private var tracked: [String: Tracked] = [:]
    private var lastCall: Date?
    private var disabledUntil: Date?
    private var health: Health = .notChecked
    private var reportedHealth: Health = .notChecked
    private var task: Task<Void, Never>?

    public init(
        runner: any ProcessRunning = ProcessRunner(), environment: [String: String], homeDirectory: URL,
        config: Config = Config()
    ) {
        self.init(
            gh: ClaudeCLILocator().locate(executable: "gh", environment: environment, home: homeDirectory),
            runner: runner, environment: environment, config: config)
    }

    /// Explicit `gh` location (tests; nil = not installed).
    init(
        gh: URL?, runner: any ProcessRunning = ProcessRunner(), environment: [String: String], config: Config = Config()
    ) {
        self.gh = gh
        self.runner = runner
        self.environment = environment
        self.config = config
    }

    public func events() -> AsyncStream<Event> {
        let (stream, continuation) = AsyncStream.makeStream(of: Event.self)
        let interval = config.tick
        task = Task(priority: .utility) { [weak self] in
            while !Task.isCancelled {
                guard let self else { break }
                for event in await self.tick(now: Date()) { continuation.yield(event) }
                try? await Task.sleep(for: interval)
            }
            continuation.finish()
        }
        continuation.onTermination = { [weak self] _ in Task { await self?.stop() } }
        return stream
    }

    public func stop() {
        task?.cancel()
        task = nil
    }

    /// Sessions with a branch; others are forgotten.
    public func update(_ candidates: [Candidate]) {
        let valid = candidates.filter { Self.isWatchable(branch: $0.branch) }
        var next: [String: Tracked] = [:]
        for candidate in valid {
            if var existing = tracked[candidate.sessionId], existing.candidate.branch == candidate.branch,
                existing.candidate.cwd == candidate.cwd
            {
                existing.candidate = candidate
                next[candidate.sessionId] = existing
            } else {
                next[candidate.sessionId] = Tracked(candidate: candidate)
            }
        }
        tracked = next
    }

    /// The status line knows the PR number (and review state) without a lookup.
    public func applyStatusLine(sessionId: String, pr: StatusLinePullRequest?) {
        guard var entry = tracked[sessionId], let pr else { return }
        if entry.number != pr.number {
            entry.number = pr.number
            entry.lastView = nil
        }
        entry.statusLineReview =
            switch pr.review {
            case .approved: .approved
            case .changesRequested: .changesRequested
            case .pending: .required
            case .draft, nil: nil
            }
        tracked[sessionId] = entry
    }

    // MARK: Scheduling (internal for tests)

    func tick(now: Date) async -> [Event] {
        guard let gh else { return setHealth(.ghMissing) }
        if let disabledUntil, now < disabledUntil { return [] }
        if let lastCall, now.timeIntervalSince(lastCall) < config.minCallInterval { return [] }
        guard let job = nextJob(now: now) else { return [] }
        lastCall = now
        switch job {
        case .lookup(let id): return await lookup(id, gh: gh, now: now)
        case .view(let id, let number): return await view(id, number: number, gh: gh, now: now)
        }
    }

    private func nextJob(now: Date) -> Job? {
        let due = tracked.values.compactMap { entry -> (Job, Date)? in
            if let number = entry.number {
                guard entry.candidate.isIdle else { return nil }
                if let last = entry.lastView, now.timeIntervalSince(last) < config.refreshInterval { return nil }
                return (.view(entry.candidate.sessionId, number), entry.lastView ?? .distantPast)
            }
            if let last = entry.lastLookup, now.timeIntervalSince(last) < config.lookupInterval { return nil }
            return (.lookup(entry.candidate.sessionId), entry.lastLookup ?? .distantPast)
        }
        return due.min { $0.1 < $1.1 }?.0
    }

    private func lookup(_ id: String, gh: URL, now: Date) async -> [Event] {
        guard var entry = tracked[id] else { return [] }
        entry.lastLookup = now
        tracked[id] = entry
        let arguments = [
            "pr", "list", "--head", entry.candidate.branch, "--state", "open", "--limit", "1", "--json",
            "number,url,title,isDraft",
        ]
        guard let output = await runGH(gh, arguments, cwd: entry.candidate.cwd, now: now) else { return pendingHealth }
        var events = setHealth(.ok)
        if let found = GitHubPR.parseList(output) {
            entry.number = found.number
            entry.lastView = nil
            entry.status = PRStatus(
                number: found.number, url: found.url, title: found.title, ci: .none,
                review: entry.statusLineReview ?? .none, isDraft: found.isDraft, checkedAt: now)
            tracked[id] = entry
            events.append(.status(sessionId: id, entry.status))
        }
        return events
    }

    private func view(_ id: String, number: Int, gh: URL, now: Date) async -> [Event] {
        guard var entry = tracked[id] else { return [] }
        entry.lastView = now
        tracked[id] = entry
        let arguments = [
            "pr", "view", String(number), "--json", "number,url,title,state,isDraft,reviewDecision,statusCheckRollup",
        ]
        guard let output = await runGH(gh, arguments, cwd: entry.candidate.cwd, now: now) else { return pendingHealth }
        var events = setHealth(.ok)
        guard let parsed = GitHubPR.parseView(output, checkedAt: now) else { return events }
        switch parsed.state {
        case "MERGED":
            entry.number = nil
            entry.status = nil
            entry.lastLookup = now
            events.append(.merged(sessionId: id, number: number))
        case "CLOSED":
            entry.number = nil
            entry.status = nil
            entry.lastLookup = now
            events.append(.status(sessionId: id, nil))
        default:
            var status = parsed.status
            if status.review == .none, let review = entry.statusLineReview { status.review = review }
            let previous = entry.status
            entry.status = status
            var comparablePrevious = previous
            comparablePrevious?.checkedAt = status.checkedAt
            if comparablePrevious != status { events.append(.status(sessionId: id, status)) }
        }
        tracked[id] = entry
        return events
    }

    /// A health event when health changed since it was last reported.
    private var pendingHealth: [Event] {
        guard health != reportedHealth else { return [] }
        reportedHealth = health
        return [.health(health)]
    }

    /// Runs `gh` in the session's folder; nil on failure (health updated).
    private func runGH(_ gh: URL, _ arguments: [String], cwd: String, now: Date) async -> Data? {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: cwd, isDirectory: &isDirectory), isDirectory.boolValue else {
            return nil
        }
        do {
            let result = try await runner.run(
                executable: gh, arguments: arguments, environment: environment,
                currentDirectory: URL(fileURLWithPath: cwd, isDirectory: true), timeout: .seconds(15))
            if result.exitCode == 0 { return result.stdout }
            let message = String(bytes: result.stderr.prefix(2048), encoding: .utf8) ?? ""
            if message.contains("auth login") || message.contains("not logged") || message.contains("authentication") {
                disabledUntil = now.addingTimeInterval(config.authBackoff)
                health = .unauthenticated
            } else if result.timedOut {
                health = .failing("gh timed out")
            }
            // Other failures (not a repo, no remote, no PRs) are normal for some folders.
            return nil
        } catch {
            health = .failing("gh could not be launched")
            return nil
        }
    }

    private func setHealth(_ next: Health) -> [Event] {
        health = next
        return pendingHealth
    }

    /// Branch names go to `gh` as argv; reject anything that could read as a flag or is a default branch.
    static func isWatchable(branch: String) -> Bool {
        guard !branch.isEmpty, branch.count <= 200, !branch.hasPrefix("-"),
            !["main", "master", "HEAD"].contains(branch)
        else { return false }
        return branch.allSatisfy { $0.isLetter || $0.isNumber || "._/-+@".contains($0) }
    }
}

/// Parses `gh pr list|view --json …` output.
enum GitHubPR {
    struct Listed: Equatable {
        var number: Int
        var url: URL?
        var title: String
        var isDraft: Bool
    }

    static func parseList(_ data: Data) -> Listed? {
        guard let first = (try? JSONValue(data: data))?.array?.first, let number = first["number"]?.int, number > 0
        else { return nil }
        return Listed(
            number: number, url: first["url"]?.string.flatMap(URL.init(string:)),
            title: Validate.clamp(first["title"]?.string ?? "", maxLength: 200),
            isDraft: first["isDraft"]?.bool ?? false)
    }

    static func parseView(_ data: Data, checkedAt: Date) -> (state: String, status: PRStatus)? {
        guard let root = try? JSONValue(data: data), let number = root["number"]?.int, number > 0 else { return nil }
        let status = PRStatus(
            number: number, url: root["url"]?.string.flatMap(URL.init(string:)),
            title: Validate.clamp(root["title"]?.string ?? "", maxLength: 200),
            ci: ci(from: root["statusCheckRollup"]?.array ?? []), review: review(from: root["reviewDecision"]?.string),
            isDraft: root["isDraft"]?.bool ?? false, checkedAt: checkedAt)
        return (root["state"]?.string ?? "OPEN", status)
    }

    /// CheckRuns report `status` + `conclusion`; legacy status contexts report `state`.
    static func ci(from checks: [JSONValue]) -> PRStatus.CI {
        guard !checks.isEmpty else { return .none }
        let failing: Set<String> = ["FAILURE", "ERROR", "CANCELLED", "TIMED_OUT", "ACTION_REQUIRED", "STARTUP_FAILURE"]
        var pending = false
        for check in checks {
            let conclusion = check["conclusion"]?.string ?? ""
            let state = check["state"]?.string ?? ""
            if failing.contains(conclusion) || failing.contains(state) { return .failing }
            let status = check["status"]?.string
            if (status != nil && status != "COMPLETED") || ["PENDING", "EXPECTED"].contains(state) { pending = true }
        }
        return pending ? .pending : .passing
    }

    static func review(from decision: String?) -> PRStatus.Review {
        switch decision {
        case "APPROVED": .approved
        case "CHANGES_REQUESTED": .changesRequested
        case "REVIEW_REQUIRED": .required
        default: .none
        }
    }
}
