import Foundation
import Testing

@testable import KaishaCore

/// Plan-limit checks (ADR-0007): the `rate_limit_event` parser, the request itself and when it runs.
/// No test sends a real request: the checker runs with `CannedRunner`.
enum LimitsCheckFixture {
    static let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
        .appending(path: "Fixtures/limits-check/stream.jsonl")
    static func stream() throws -> Data { try Data(contentsOf: url) }

    static func line(_ info: String) -> Data { Data(#"{"type":"rate_limit_event","rate_limit_info":\#(info)}"#.utf8) }
}

/// Records every call and answers with one canned result (or a launch failure).
final class CannedRunner: ProcessRunning, @unchecked Sendable {  // guarded by `lock`
    struct Call: Sendable {
        let executable: URL
        let arguments: [String]
        let environment: [String: String]?
        let currentDirectory: URL?
        let timeout: Duration
    }

    private let lock = NSLock()
    private var recorded: [Call] = []
    private let result: ProcessResult?

    init(stdout: Data = Data(), stderr: Data = Data(), exitCode: Int32 = 0, timedOut: Bool = false) {
        result = ProcessResult(exitCode: exitCode, stdout: stdout, stderr: stderr, timedOut: timedOut)
    }

    init(launchFails: Void) { result = nil }

    var calls: [Call] { lock.withLock { recorded } }

    func run(
        executable: URL, arguments: [String], environment: [String: String]?, currentDirectory: URL?,
        timeout: Duration
    ) async throws -> ProcessResult {
        lock.withLock {
            recorded.append(
                Call(
                    executable: executable, arguments: arguments, environment: environment,
                    currentDirectory: currentDirectory, timeout: timeout))
        }
        guard let result else { throw ProcessRunnerError.launchFailed("no such file") }
        return result
    }
}

@Suite("Rate limit event")
struct RateLimitEventTests {
    @Test("the captured stream gives both windows from unifiedWindows")
    func captured() throws {
        let limits = try #require(
            RateLimitEvent.limits(streamJSON: LimitsCheckFixture.stream(), rootId: "default", capturedAt: .t0))
        #expect(limits.source == .check)
        #expect(limits.capturedAt == .t0)
        #expect(limits.fiveHour == .init(usedPercentage: 28, resetsAt: Date(timeIntervalSince1970: 1_796_263_800)))
        #expect(limits.sevenDay == .init(usedPercentage: 11, resetsAt: Date(timeIntervalSince1970: 1_796_378_400)))
    }

    struct Case: Sendable, CustomTestStringConvertible {
        let name: String
        let info: String
        let five: Double?
        let week: Double?
        var testDescription: String { name }
    }

    @Test(
        "which windows an event gives",
        arguments: [
            Case(
                name: "documented fields only: the binding window",
                info: #"{"status":"allowed","rateLimitType":"seven_day","utilization":0.913,"resetsAt":1796378400}"#,
                five: nil, week: 91.3),
            Case(
                name: "snake_case, as the SDK docs spell it",
                info: #"{"rate_limit_type":"five_hour","utilization":0.5,"resets_at":1796263800}"#, five: 50, week: nil),
            Case(
                name: "unifiedWindows wins over the top-level window",
                info: #"{"rateLimitType":"five_hour","utilization":0.9,"#
                    + #""unifiedWindows":{"five_hour":{"utilization":0.27},"seven_day":{"utilization":0.11}}}"#,
                five: 27, week: 11),
            Case(
                name: "over the limit is capped at 100",
                info: #"{"unifiedWindows":{"five_hour":{"utilization":1.04}}}"#, five: 100, week: nil),
            Case(
                name: "model-specific weekly windows aren't the plan's",
                info: #"{"rateLimitType":"seven_day_opus","utilization":0.4}"#, five: nil, week: nil),
            Case(
                name: "no utilization", info: #"{"status":"allowed","rateLimitType":"five_hour"}"#, five: nil, week: nil
            ),
            Case(name: "not an object", info: #""allowed""#, five: nil, week: nil),
        ])
    func windows(_ row: Case) {
        let limits = RateLimitEvent.limits(
            streamJSON: LimitsCheckFixture.line(row.info), rootId: "default", capturedAt: .t0)
        #expect(limits?.fiveHour?.usedPercentage == row.five)
        #expect(limits?.sevenDay?.usedPercentage == row.week)
    }

    @Test("milliseconds and ISO reset times; the last event in the stream wins; other lines are skipped")
    func resetsAndOrder() throws {
        var stream = Data("not json\n".utf8)
        stream += LimitsCheckFixture.line(#"{"rateLimitType":"five_hour","utilization":0.1,"resetsAt":1796263800000}"#)
        stream += Data("\n{\"type\":\"result\",\"rate_limit_event\":1}\n".utf8)
        stream += LimitsCheckFixture.line(
            #"{"rateLimitType":"five_hour","utilization":0.2,"resetsAt":"2026-12-03T02:10:00Z"}"#)
        let limits = try #require(RateLimitEvent.limits(streamJSON: stream, rootId: "default", capturedAt: .t0))
        #expect(limits.fiveHour?.usedPercentage == 20)
        #expect(limits.fiveHour?.resetsAt == Date(timeIntervalSince1970: 1_796_263_800))
        let millis = RateLimitEvent.limits(
            streamJSON: LimitsCheckFixture.line(
                #"{"rateLimitType":"five_hour","utilization":0.1,"resetsAt":1796263800000}"#),
            rootId: "default", capturedAt: .t0)
        #expect(millis?.fiveHour?.resetsAt == Date(timeIntervalSince1970: 1_796_263_800))
    }

    @Test("reset times that aren't real dates are dropped, so a countdown can't trap")
    func absurdResets() {
        for raw in ["1e300", "-5", "0", "4102444800"] {
            let limits = RateLimitEvent.limits(
                streamJSON: LimitsCheckFixture.line(
                    #"{"rateLimitType":"five_hour","utilization":0.5,"resetsAt":"# + raw + "}"),
                rootId: "default", capturedAt: .t0)
            #expect(limits?.fiveHour?.usedPercentage == 50, "\(raw)")
            #expect(limits?.fiveHour?.resetsAt == nil, "\(raw)")
        }
        let card = TimeCard.make(
            limits: PlanLimits(
                rootId: "default", capturedAt: .t0,
                fiveHour: .init(usedPercentage: 10, resetsAt: Date(timeIntervalSince1970: 1e15)), sevenDay: nil),
            enhancedModeOn: true, now: .t0, calendar: utc, locale: Locale(identifier: "en_GB"))
        #expect(card.bars.first?.percentText == "10%")
    }

    @Test("no event, no limits")
    func none() {
        #expect(RateLimitEvent.limits(streamJSON: Data(), rootId: "default", capturedAt: .t0) == nil)
        let result = Data(#"{"type":"result","subtype":"success"}"#.utf8)
        #expect(RateLimitEvent.limits(streamJSON: result, rootId: "default", capturedAt: .t0) == nil)
    }
}

@Suite("Plan limits checker")
struct PlanLimitsCheckerTests {
    let home = URL(fileURLWithPath: "/Users/someone", isDirectory: true)
    let claude = URL(fileURLWithPath: "/Users/someone/.local/bin/claude")

    func checker(
        _ runner: CannedRunner, executable: URL? = URL(fileURLWithPath: "/Users/someone/.local/bin/claude"),
        root: URL? = nil, environment: [String: String] = ["PATH": "/usr/bin", "HOME": "/Users/someone"]
    ) -> (PlanLimitsChecker, URL) {
        let work = FileManager.default.temporaryDirectory.appending(path: "kaisha-limits-\(UUID().uuidString)")
        let rootPath = root ?? home.appending(path: ".claude", directoryHint: .isDirectory)
        return (
            PlanLimitsChecker(
                executable: executable, root: .make(path: rootPath, isDefault: true), runner: runner,
                environment: environment, homeDirectory: home, workDirectory: work), work
        )
    }

    @Test("one small, isolated request: Haiku, no tools, no MCP, no hooks, nothing saved, argv only")
    func request() async throws {
        let runner = CannedRunner(stdout: try LimitsCheckFixture.stream())
        let (checker, work) = checker(
            runner, environment: ["PATH": "/usr/bin", "ANTHROPIC_API_KEY": "k", "ANTHROPIC_AUTH_TOKEN": "t"])
        defer { try? FileManager.default.removeItem(at: work) }
        let outcome = await checker.check(now: .t0)
        guard case .limits(let limits) = outcome else {
            Issue.record("expected limits, got \(outcome)")
            return
        }
        #expect(limits.fiveHour?.usedPercentage == 28)
        let call = try #require(runner.calls.first)
        #expect(runner.calls.count == 1)
        #expect(call.executable == claude)
        #expect(
            call.arguments == [
                "-p", "OK", "--model", "haiku", "--output-format", "stream-json", "--verbose", "--max-turns", "1",
                "--tools", "", "--system-prompt", "Reply with OK.", "--safe-mode", "--strict-mcp-config",
                "--no-session-persistence", "--settings", #"{"disableAllHooks":true}"#,
            ])
        #expect(call.currentDirectory == work)
        #expect(call.timeout == .seconds(60))
        // The subscription's login, never an API key; the standard root runs without CLAUDE_CONFIG_DIR.
        #expect(call.environment?["ANTHROPIC_API_KEY"] == nil)
        #expect(call.environment?["ANTHROPIC_AUTH_TOKEN"] == nil)
        #expect(call.environment?["CLAUDE_CONFIG_DIR"] == nil)
        #expect(call.environment?["PATH"] == "/usr/bin")
        // Its working folder exists and is private.
        let attributes = try FileManager.default.attributesOfItem(atPath: work.path)
        #expect((attributes[.posixPermissions] as? Int) == 0o700)
    }

    @Test("another root gets its own CLAUDE_CONFIG_DIR")
    func otherRoot() async {
        let runner = CannedRunner(stdout: Data())
        let (checker, work) = checker(runner, root: URL(fileURLWithPath: "/tmp/other-root", isDirectory: true))
        defer { try? FileManager.default.removeItem(at: work) }
        _ = await checker.check(now: .t0)
        #expect(runner.calls.first?.environment?["CLAUDE_CONFIG_DIR"] == "/tmp/other-root")
    }

    struct FailureCase: Sendable, CustomTestStringConvertible {
        let name: String
        let stdout: String
        let stderr: String
        let exitCode: Int32
        let timedOut: Bool
        let expected: String
        var testDescription: String { name }
    }

    @Test(
        "failures give a short reason, never Claude Code's output",
        arguments: [
            FailureCase(
                name: "not logged in", stdout: "", stderr: "Invalid API key · Please run /login", exitCode: 1,
                timedOut: false, expected: "Claude Code isn't logged in"),
            FailureCase(
                name: "timed out", stdout: "", stderr: "", exitCode: 15, timedOut: true,
                expected: "Claude Code didn't answer within a minute"),
            FailureCase(
                name: "error exit", stdout: "", stderr: "secret details", exitCode: 2, timedOut: false,
                expected: "Claude Code stopped with an error (exit code 2)"),
            FailureCase(
                name: "no event (an API key or a plan without limits)",
                stdout: #"{"type":"result","subtype":"success"}"#, stderr: "", exitCode: 0, timedOut: false,
                expected: "The reply had no plan limits (only Pro, Max and Ultra plans have them)"),
        ])
    func failures(_ row: FailureCase) async {
        let runner = CannedRunner(
            stdout: Data(row.stdout.utf8), stderr: Data(row.stderr.utf8), exitCode: row.exitCode,
            timedOut: row.timedOut)
        let (checker, work) = checker(runner)
        defer { try? FileManager.default.removeItem(at: work) }
        #expect(await checker.check(now: .t0) == .failed(row.expected))
    }

    @Test("limits in the output count even if the process then fails")
    func limitsThenError() async throws {
        let runner = CannedRunner(stdout: try LimitsCheckFixture.stream(), exitCode: 1)
        let (checker, work) = checker(runner)
        defer { try? FileManager.default.removeItem(at: work) }
        guard case .limits = await checker.check(now: .t0) else {
            Issue.record("expected limits")
            return
        }
    }

    @Test("no claude, or it can't start")
    func unavailable() async {
        let (missing, work1) = checker(CannedRunner(), executable: nil)
        defer { try? FileManager.default.removeItem(at: work1) }
        #expect(await missing.check(now: .t0) == .failed("Claude Code wasn't found"))
        let (broken, work2) = checker(CannedRunner(launchFails: ()))
        defer { try? FileManager.default.removeItem(at: work2) }
        #expect(await broken.check(now: .t0) == .failed("Claude Code couldn't start"))
    }
}

@Suite("Limit check schedule")
struct LimitsCheckScheduleTests {
    func reading(ageMinutes: Double, source: PlanLimits.Source = .check) -> PlanLimits {
        PlanLimits(
            rootId: "default", capturedAt: .t0.plus(-ageMinutes * 60),
            fiveHour: .init(usedPercentage: 10, resetsAt: nil), sevenDay: nil, source: source)
    }

    struct Case: Sendable, CustomTestStringConvertible {
        let name: String
        var enabled = true
        var readingAge: Double?
        var source: PlanLimits.Source = .check
        var lastAttemptAge: Double?
        var failures = 0
        var active = true
        var requested = false
        let expected: Bool
        var testDescription: String { name }
    }

    @Test(
        "when a check runs",
        arguments: [
            Case(name: "off", enabled: false, expected: false),
            Case(name: "on, nothing read yet, a session works", expected: true),
            Case(name: "on, nothing read yet, all sessions quiet", active: false, expected: false),
            Case(name: "quiet, but the menu opened", active: false, requested: true, expected: true),
            Case(name: "a 10-minute-old reading is fresh enough", readingAge: 10, expected: false),
            Case(name: "a 16-minute-old reading is not", readingAge: 16, lastAttemptAge: 16, expected: true),
            Case(
                name: "the menu wants one newer than 5 minutes", readingAge: 6, lastAttemptAge: 6, requested: true,
                expected: true),
            Case(
                name: "a fresh status line makes checks unneeded", readingAge: 2, source: .statusLine, requested: true,
                expected: false),
            Case(name: "no more than every 15 minutes on their own", lastAttemptAge: 10, expected: false),
            Case(
                name: "after one failure: 15 minutes, even when asked", lastAttemptAge: 10, failures: 1,
                requested: true, expected: false),
            Case(name: "after one failure, 15 minutes later", lastAttemptAge: 16, failures: 1, expected: true),
            Case(name: "after three failures: an hour", lastAttemptAge: 50, failures: 3, expected: false),
            Case(name: "after many failures: 4 hours at most", lastAttemptAge: 241, failures: 9, expected: true),
        ])
    func schedule(_ row: Case) {
        var schedule = LimitsCheckSchedule(enabled: row.enabled)
        if let age = row.lastAttemptAge {
            for _ in 0..<max(1, row.failures) {
                schedule.begin(now: .t0.plus(-age * 60))
                schedule.finish(error: row.failures > 0 ? "x" : nil)
            }
        }
        #expect(schedule.failures == row.failures)
        let latest = row.readingAge.map { reading(ageMinutes: $0, source: row.source) }
        #expect(
            schedule.shouldCheck(now: .t0, latest: latest, sessionActive: row.active, requested: row.requested)
                == row.expected)
    }

    @Test("one at a time; turning checks on again forgets old failures")
    func runningAndReset() {
        var schedule = LimitsCheckSchedule(enabled: true)
        schedule.begin(now: .t0)
        #expect(schedule.status.running)
        #expect(!schedule.shouldCheck(now: .t0.plus(3600), latest: nil, sessionActive: true, requested: true))
        schedule.finish(error: "Busy")
        #expect(schedule.status.lastError == "Busy")
        #expect(!schedule.status.running)
        schedule.setEnabled(false)
        schedule.setEnabled(true)
        #expect(schedule.failures == 0)
        #expect(schedule.status.lastError == nil)
        #expect(schedule.shouldCheck(now: .t0.plus(60), latest: nil, sessionActive: true, requested: true))
    }

    struct RefreshCase: Sendable, CustomTestStringConvertible {
        let name: String
        var enabled = true
        var running = false
        var readingAge: Double?
        var source: PlanLimits.Source = .check
        var lastAttemptAge: Double?
        var failures = 0
        /// Minutes from now; nil for "now".
        let expected: Double?
        var expectOff = false
        var expectRunning = false
        var testDescription: String { name }
    }

    @Test(
        "what a refresh may do",
        arguments: [
            RefreshCase(name: "checks off: re-read only", enabled: false, expected: nil, expectOff: true),
            RefreshCase(name: "one is running", running: true, expected: nil, expectRunning: true),
            RefreshCase(name: "nothing read or tried yet, every session quiet: check now", expected: nil),
            RefreshCase(name: "a 10-minute-old reading: 5 minutes more", readingAge: 10, expected: 5),
            RefreshCase(
                name: "a 2-minute-old status line: 13 minutes more", readingAge: 2, source: .statusLine, expected: 13),
            RefreshCase(name: "a 16-minute-old reading: check now", readingAge: 16, lastAttemptAge: 16, expected: nil),
            RefreshCase(
                name: "a check 10 minutes ago that read nothing: 5 more", lastAttemptAge: 10, expected: 5),
            RefreshCase(
                name: "a check the menu ran 6 minutes ago: 9 more, not the menu's 5", readingAge: 6, lastAttemptAge: 6,
                expected: 9),
            RefreshCase(
                name: "after three failures: the hour's back-off", lastAttemptAge: 50, failures: 3, expected: 10),
        ])
    func refresh(_ row: RefreshCase) {
        var schedule = LimitsCheckSchedule(enabled: row.enabled)
        if let age = row.lastAttemptAge {
            for _ in 0..<max(1, row.failures) {
                schedule.begin(now: .t0.plus(-age * 60))
                schedule.finish(error: row.failures > 0 ? "x" : nil)
            }
        }
        if row.running { schedule.begin(now: .t0.plus(-60)) }
        let latest = row.readingAge.map { reading(ageMinutes: $0, source: row.source) }
        let decision = schedule.refreshCheck(now: .t0, latest: latest)
        if row.expectOff {
            #expect(decision == .off)
        } else if row.expectRunning {
            #expect(decision == .running)
        } else if let minutes = row.expected {
            #expect(decision == .notBefore(.t0.plus(minutes * 60)))
        } else {
            #expect(decision == .now)
        }
        // A refresh never allows what the automatic schedule wouldn't, apart from needing a working session.
        if decision == .now {
            #expect(schedule.shouldCheck(now: .t0, latest: latest, sessionActive: true, requested: false))
        }
    }

    /// A check the simulation started: when, whether a refresh started it, how old the freshest reading was.
    struct CheckStart {
        let at: Date
        let byRefresh: Bool
        let readingAge: TimeInterval?
    }

    /// Presses refresh every 10 seconds for 2 hours. `menuEvery`: the menu also opens that often (its own
    /// 5-minute rule); `statusLineEvery`: a terminal session's status line brings a reading that often.
    /// Returns each check's start, whether a refresh started it, and how old the freshest reading was then.
    func pressRepeatedly(
        checksFail: Bool, menuEvery: Int? = nil, statusLineEvery: Int? = nil
    ) -> [CheckStart] {
        var schedule = LimitsCheckSchedule(enabled: true)
        var latest: PlanLimits?
        var started: [CheckStart] = []
        func run(_ now: Date, byRefresh: Bool) {
            started.append(
                CheckStart(
                    at: now, byRefresh: byRefresh, readingAge: latest.map { now.timeIntervalSince($0.capturedAt) }))
            schedule.begin(now: now)
            #expect(schedule.status.nextCheckAt == nil)
            schedule.finish(error: checksFail ? "x" : nil)
            if !checksFail {
                latest = PlanLimits(
                    rootId: "default", capturedAt: now, fiveHour: .init(usedPercentage: 10, resetsAt: nil),
                    sevenDay: nil, source: .check)
            }
        }
        for second in stride(from: 0, through: 2 * 3600, by: 10) {
            let now = Date.t0.plus(Double(second))
            if let every = statusLineEvery, second > 0, second % every == 0 {
                latest = PlanLimits(
                    rootId: "default", capturedAt: now, fiveHour: .init(usedPercentage: 10, resetsAt: nil),
                    sevenDay: nil, source: .statusLine)
            }
            if let every = menuEvery, second % every == 0,
                schedule.shouldCheck(now: now, latest: latest, sessionActive: false, requested: true)
            {
                run(now, byRefresh: false)
            }
            switch schedule.refreshCheck(now: now, latest: latest) {
            case .now:
                run(now, byRefresh: true)
            case .notBefore(let next):
                #expect(next > now)
                schedule.refreshRefused(until: next)
                #expect(schedule.status.nextCheckAt == next)
            case .off, .running:
                Issue.record("checks are on and none is running")
            }
        }
        return started
    }

    @Test("pressing refresh every 10 seconds for 2 hours: one check per quarter hour, no more")
    func refreshPressedOften() {
        let started = pressRepeatedly(checksFail: false)
        #expect(started.map { $0.at.timeIntervalSince(.t0) / 60 } == [0, 15, 30, 45, 60, 75, 90, 105, 120])
    }

    @Test("pressing refresh while checks keep failing: the back-off still holds")
    func refreshPressedWhileFailing() {
        let started = pressRepeatedly(checksFail: true)
        // 15 minutes, then 30, then an hour; the next (2 h later) is past the 2 hours.
        #expect(started.map { $0.at.timeIntervalSince(.t0) / 60 } == [0, 15, 45, 105])
    }

    @Test(
        "with the menu opening and status lines arriving, a refresh never checks within 15 minutes of anything",
        arguments: [(300, nil), (300, 20 * 60), (60, 7 * 60), (nil, 25 * 60)] as [(Int?, Int?)])
    func refreshAmongOthers(menuEvery: Int?, statusLineEvery: Int?) {
        let started = pressRepeatedly(checksFail: false, menuEvery: menuEvery, statusLineEvery: statusLineEvery)
        for (index, check) in started.enumerated() where check.byRefresh {
            if index > 0 { #expect(check.at.timeIntervalSince(started[index - 1].at) >= 15 * 60) }
            if let age = check.readingAge { #expect(age >= 15 * 60) }
        }
    }
}

@Suite("Plan limits storage")
struct PlanLimitsStorageTests {
    @Test("readings saved before limit checks load as status line ones; the source round-trips")
    func source() throws {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let old = Data(
            #"{"rootId":"default","capturedAt":"2026-11-28T10:00:00Z","fiveHour":{"usedPercentage":63}}"#.utf8)
        #expect(try decoder.decode(PlanLimits.self, from: old).source == .statusLine)

        let directory = FileManager.default.temporaryDirectory.appending(path: "kaisha-limits-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let store = PlanLimitsStore(appSupport: directory)
        let reading = PlanLimits(
            rootId: "default", capturedAt: Date(timeIntervalSince1970: 1_796_000_000),
            fiveHour: .init(usedPercentage: 28, resetsAt: nil), sevenDay: nil, source: .check)
        store.save(["default": reading])
        #expect(store.load()["default"] == reading)
    }
}

@Suite("Session activity")
struct SessionActivityTests {
    @Test("working, or idle less than the window; leaving never counts")
    func active() {
        var session = SessionState(
            id: "s", rootId: "default", name: "n", cwd: "/p", entrypoint: .cli, activity: .idle, now: .t0)
        #expect(session.isActive(within: 3600, now: .t0))
        session.idleStartedAt = .t0.plus(-30 * 60)
        #expect(session.isActive(within: 3600, now: .t0))
        session.idleStartedAt = .t0.plus(-6 * 86400)
        #expect(!session.isActive(within: 3600, now: .t0))
        session.idleStartedAt = nil
        session.activity = .leaving
        #expect(!session.isActive(within: 3600, now: .t0))
        // Working counts however long; waiting on you counts only for the window.
        session.activitySince = .t0.plus(-5 * 3600)
        session.activity = .coding(target: nil)
        #expect(session.isActive(within: 3600, now: .t0))
        session.activity = .needsPermission(tool: "Bash")
        #expect(!session.isActive(within: 3600, now: .t0))
        session.activitySince = .t0.plus(-10 * 60)
        #expect(session.isActive(within: 3600, now: .t0))
    }
}

@Suite("Pipeline limit checks", .serialized)
struct PipelineLimitsCheckTests {
    @Test("turning checks on fills the snapshot; the check's own session never shows")
    func checkFillsSnapshot() async throws {
        let temp = try ShortTempDirectory()
        let claude = temp.url.appending(path: "c")
        let appSupport = temp.url.appending(path: "a")
        try FileManager.default.createDirectory(
            at: claude.appending(path: "sessions"), withIntermediateDirectories: true)
        try registryJSON(pid: 4747, sessionId: "47474747-4747-4747-8747-474747474747", status: "busy", name: "Yours")
            .write(to: claude.appending(path: "sessions/4747.json"))
        try registryJSON(
            pid: 4848, sessionId: "48484848-4848-4848-8848-484848484848", status: "busy", name: "Check",
            cwd: appSupport.appending(path: "limits-check").path
        ).write(to: claude.appending(path: "sessions/4848.json"))
        let paths = Paths(
            kaishaHome: temp.url.appending(path: "k"), appSupport: appSupport,
            claudeRoots: [ClaudeRoot.make(path: claude, isDefault: true)], homeDirectory: temp.url)
        let runner = CannedRunner(stdout: try LimitsCheckFixture.stream())
        let pipeline = SessionPipeline(
            paths: paths, environment: ["PATH": "/nonexistent", "KAISHA_LIMITS_CHECK_BIN": "/stand-in/claude"],
            runner: runner, liveness: FakeLiveness(alive: [4747, 4848]), enableIngest: false, prConfig: nil)
        let stream = await pipeline.snapshots()
        var iterator = stream.makeAsyncIterator()

        var seated: OfficeSnapshot?
        while seated == nil, let snapshot = await iterator.next() {
            if !snapshot.allSessions.isEmpty { seated = snapshot }
        }
        #expect(seated?.allSessions.map(\.name) == ["Yours"])
        #expect(seated?.health.limitsCheck.enabled == false)
        #expect(seated?.limits == nil)

        await pipeline.setLimitsCheckEnabled(true)
        var filled: OfficeSnapshot?
        while filled == nil, let snapshot = await iterator.next() {
            if snapshot.limits != nil { filled = snapshot }
        }
        let snapshot = try #require(filled)
        #expect(snapshot.limits?.source == .check)
        #expect(snapshot.limits?.fiveHour?.usedPercentage == 28)
        let check = snapshot.health.limitsCheck
        #expect(check == LimitsCheckStatus(enabled: true, lastAttempt: check.lastAttempt))
        #expect(snapshot.allSessions.map(\.name) == ["Yours"])
        let checks = runner.calls.filter { $0.arguments.first == "-p" }
        #expect(checks.count == 1)
        #expect(checks.first?.executable.path == "/stand-in/claude")
        // Saved, so the Time Card survives a relaunch.
        #expect(PlanLimitsStore(appSupport: appSupport).load()["default"]?.source == .check)

        // Fresh now: asking again (the menu opening) doesn't send another request.
        await pipeline.requestLimitsCheck()
        #expect(runner.calls.filter { $0.arguments.first == "-p" }.count == 1)
        await pipeline.stop()
    }

    @Test("an app hosting XCTest never runs a real check, even on the standard root")
    func xctestHostNeedsStandIn() async throws {
        let temp = try ShortTempDirectory()
        let paths = Paths(
            kaishaHome: temp.url.appending(path: "k"), appSupport: temp.url.appending(path: "a"),
            claudeRoots: [ClaudeRoot.make(path: temp.url.appending(path: ".claude"), isDefault: true)],
            homeDirectory: temp.url)
        let runner = CannedRunner()
        let checker = try #require(
            SessionPipeline.makeLimitsChecker(
                paths: paths, cli: URL(fileURLWithPath: "/usr/local/bin/claude"),
                environment: ["XCTestConfigurationFilePath": "/tmp/x.xctestconfiguration"], runner: runner))
        #expect(await checker.check(now: .t0) == .failed("Checks don't run in tests"))
        #expect(runner.calls.isEmpty)
        // The standard root outside tests uses the real CLI, and the stand-in can't replace it.
        let real = try #require(
            SessionPipeline.makeLimitsChecker(
                paths: paths, cli: URL(fileURLWithPath: "/usr/local/bin/claude"),
                environment: ["KAISHA_LIMITS_CHECK_BIN": "/tmp/other"], runner: runner))
        _ = await real.check(now: .t0)
        #expect(runner.calls.first?.executable.path == "/usr/local/bin/claude")
    }

    @Test("a test root never runs a real check without a stand-in")
    func testRootNeedsStandIn() async throws {
        let temp = try ShortTempDirectory()
        let paths = Paths(
            kaishaHome: temp.url.appending(path: "k"), appSupport: temp.url.appending(path: "a"),
            claudeRoots: [ClaudeRoot.make(path: temp.url.appending(path: "c"), isDefault: true)],
            homeDirectory: temp.url)
        let checker = try #require(
            SessionPipeline.makeLimitsChecker(
                paths: paths, cli: URL(fileURLWithPath: "/usr/local/bin/claude"), environment: [:],
                runner: CannedRunner()))
        #expect(await checker.check(now: .t0) == .failed("Checks run only for your standard Claude folder"))
    }

    /// A pipeline over a temp root, its runner, and the folder (kept alive while the test runs).
    struct RefreshRig {
        let pipeline: SessionPipeline
        let runner: CannedRunner
        let temp: ShortTempDirectory
    }

    func refreshPipeline(
        root: String = "c", environment: [String: String] = ["KAISHA_LIMITS_CHECK_BIN": "/stand-in/claude"]
    ) throws -> RefreshRig {
        let temp = try ShortTempDirectory()
        let claude = temp.url.appending(path: root)
        try FileManager.default.createDirectory(
            at: claude.appending(path: "sessions"), withIntermediateDirectories: true)
        let paths = Paths(
            kaishaHome: temp.url.appending(path: "k"), appSupport: temp.url.appending(path: "a"),
            claudeRoots: [ClaudeRoot.make(path: claude, isDefault: true)], homeDirectory: temp.url)
        let runner = CannedRunner(stdout: try LimitsCheckFixture.stream())
        let pipeline = SessionPipeline(
            paths: paths, environment: environment.merging(["PATH": "/nonexistent"]) { first, _ in first },
            runner: runner, liveness: FakeLiveness(alive: []), enableIngest: false, prConfig: nil)
        return RefreshRig(pipeline: pipeline, runner: runner, temp: temp)
    }

    @Test("pressing refresh again and again sends one check per 15 minutes at most", .timeLimit(.minutes(1)))
    func refreshKeepsTheCap() async throws {
        let rig = try refreshPipeline()
        let (pipeline, runner) = (rig.pipeline, rig.runner)
        defer { withExtendedLifetime(rig) {} }
        func checks() -> Int { runner.calls.filter { $0.arguments.first == "-p" }.count }

        // Checks off: a refresh re-reads, and never checks.
        #expect(await pipeline.refreshLimits() == .off)
        #expect(checks() == 0)

        await pipeline.setLimitsCheckEnabled(true)
        #expect(checks() == 1)
        let start = Date()
        // Fifty presses in a row: still one, and each says the next is about 15 minutes away.
        for _ in 0..<50 {
            guard case .notBefore(let next) = await pipeline.refreshLimits() else {
                Issue.record("a refresh checked again within 15 minutes")
                return
            }
            #expect(next.timeIntervalSince(start) > 14 * 60)
        }
        #expect(checks() == 1)

        // Pressing every 10 seconds for the next 2 hours: a check at each quarter hour at most.
        var started = [start]
        for step in 1...720 {
            let now = start.plus(Double(step) * 10)
            if await pipeline.refreshLimits(now: now) == .now { started.append(now) }
        }
        #expect(checks() == started.count)
        #expect((8...9).contains(started.count))
        for (earlier, later) in zip(started, started.dropFirst()) {
            #expect(later.timeIntervalSince(earlier) >= 15 * 60 - 1)
        }
        await pipeline.stop()
    }

    @Test("a refresh publishes at once, and a refused one says when the next check may run", .timeLimit(.minutes(1)))
    func refreshPublishes() async throws {
        let rig = try refreshPipeline()
        let pipeline = rig.pipeline
        defer { withExtendedLifetime(rig) {} }
        let stream = await pipeline.snapshots()
        var iterator = stream.makeAsyncIterator()
        await pipeline.setLimitsCheckEnabled(true)
        var filled: OfficeSnapshot?
        while filled == nil, let snapshot = await iterator.next() {
            if snapshot.limits != nil, !snapshot.health.limitsCheck.running { filled = snapshot }
        }
        let first = try #require(filled)

        guard case .notBefore(let next) = await pipeline.refreshLimits() else {
            Issue.record("a refresh checked again within 15 minutes")
            return
        }
        var refused: OfficeSnapshot?
        while refused == nil, let snapshot = await iterator.next() {
            if snapshot.health.limitsCheck.nextCheckAt != nil { refused = snapshot }
        }
        let refusal = try #require(refused)
        #expect(refusal.health.limitsCheck.nextCheckAt == next)
        #expect(refusal.generatedAt >= first.generatedAt)
        #expect(refusal.limits == first.limits)

        // Pressing again changes nothing but the time, and still publishes: the card's countdowns start then.
        await pipeline.refreshLimits()
        let again = try #require(await iterator.next())
        #expect(again.generatedAt >= refusal.generatedAt)
        await pipeline.stop()
    }

    @Test(
        "a refresh never sends a real request from a test root or an app hosting XCTest",
        arguments: [
            ("c", [:]),
            (".claude", ["XCTestConfigurationFilePath": "/tmp/x.xctestconfiguration"]),
        ] as [(String, [String: String])])
    func refreshNeedsStandIn(root: String, environment: [String: String]) async throws {
        let rig = try refreshPipeline(root: root, environment: environment)
        let (pipeline, runner) = (rig.pipeline, rig.runner)
        defer { withExtendedLifetime(rig) {} }
        await pipeline.setLimitsCheckEnabled(true)
        // Every minute for 5 hours, well past every back-off step.
        let start = Date()
        for step in 0..<300 { await pipeline.refreshLimits(now: start.plus(Double(step) * 60)) }
        #expect(runner.calls.filter { $0.arguments.first == "-p" }.isEmpty)
        await pipeline.stop()
    }
}
