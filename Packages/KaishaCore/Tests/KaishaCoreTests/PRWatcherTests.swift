import Foundation
import Testing

@testable import KaishaCore

/// A fake `gh` on PATH: logs its argv, answers `pr list` / `pr view` from files the test controls.
struct FakeGitHub {
    let temp: TempDirectory
    var bin: URL { temp.url.appending(path: "bin") }
    var log: URL { temp.url.appending(path: "gh.log") }
    var repo: URL { temp.url.appending(path: "repo") }

    init(
        list: String = #"[{"number":42,"url":"https://github.com/o/r/pull/42","title":"Add thing","isDraft":false}]"#,
        view: String = FakeGitHub.view(state: "OPEN"), failWith stderr: String? = nil
    ) throws {
        temp = try TempDirectory()
        try FileManager.default.createDirectory(at: temp.url.appending(path: "repo"), withIntermediateDirectories: true)
        try temp.write(Data(list.utf8), to: "list.json")
        try temp.write(Data(view.utf8), to: "view.json")
        let failure = stderr.map { "echo '\($0)' >&2; exit 1" } ?? ""
        let script = """
            #!/bin/sh
            echo "$@" >> "\(temp.url.path)/gh.log"
            \(failure)
            case "$2" in
              list) cat "\(temp.url.path)/list.json" ;;
              view) cat "\(temp.url.path)/view.json" ;;
            esac
            """
        try temp.write(Data(script.utf8), to: "bin/gh")
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: bin.appending(path: "gh").path)
    }

    static func view(
        state: String, checks: String = #"[{"status":"COMPLETED","conclusion":"FAILURE"}]"#,
        review: String = "CHANGES_REQUESTED"
    ) -> String {
        #"{"number":42,"url":"https://github.com/o/r/pull/42","title":"Add thing","state":"\#(state)","#
            + #""isDraft":false,"reviewDecision":"\#(review)","statusCheckRollup":\#(checks)}"#
    }

    func setView(_ json: String) throws { try temp.write(Data(json.utf8), to: "view.json") }

    func calls() -> [String] {
        ((try? String(contentsOf: log, encoding: .utf8)) ?? "").split(separator: "\n").map(String.init)
    }

    func watcher(config: PRWatcher.Config = PRWatcher.Config()) -> PRWatcher {
        PRWatcher(gh: bin.appending(path: "gh"), environment: ["PATH": "/usr/bin:/bin"], config: config)
    }

    func candidate(idle: Bool = true, branch: String = "feature/x") -> PRWatcher.Candidate {
        PRWatcher.Candidate(sessionId: "s-000001", cwd: repo.path, branch: branch, isIdle: idle)
    }
}

@Suite("PR watcher", .serialized)
struct PRWatcherTests {
    @Test("looks up the branch's PR, then views it for CI and review")
    func lookupThenView() async throws {
        let gh = try FakeGitHub()
        let watcher = gh.watcher()
        await watcher.update([gh.candidate()])

        let first = await watcher.tick(now: .t0)
        #expect(first.contains(.health(.ok)))
        guard case .status(_, let listed?) = first.last else {
            Issue.record("no status after lookup: \(first)")
            return
        }
        #expect(listed.number == 42)
        #expect(gh.calls().first?.hasPrefix("pr list --head feature/x --state open") == true)

        #expect(await watcher.tick(now: .t0.plus(5)).isEmpty)  // global 1 call per 10 s
        let second = await watcher.tick(now: .t0.plus(10))
        guard case .status(_, let viewed?) = second.last else {
            Issue.record("no status after view: \(second)")
            return
        }
        #expect(viewed.ci == .failing)
        #expect(viewed.review == .changesRequested)
        #expect(viewed.needsAttention)
        #expect(gh.calls().last == "pr view 42 --json number,url,title,state,isDraft,reviewDecision,statusCheckRollup")
    }

    @Test("refreshes every 60 s only while idle")
    func refreshCadence() async throws {
        let gh = try FakeGitHub()
        let watcher = gh.watcher()
        await watcher.update([gh.candidate()])
        _ = await watcher.tick(now: .t0)
        _ = await watcher.tick(now: .t0.plus(10))
        #expect(gh.calls().count == 2)
        _ = await watcher.tick(now: .t0.plus(40))
        #expect(gh.calls().count == 2)  // < 60 s since the last view
        await watcher.update([gh.candidate(idle: false)])
        _ = await watcher.tick(now: .t0.plus(100))
        #expect(gh.calls().count == 2)  // busy sessions aren't polled
        await watcher.update([gh.candidate(idle: true)])
        _ = await watcher.tick(now: .t0.plus(110))
        #expect(gh.calls().count == 3)
    }

    @Test("a merge is reported once and clears the PR")
    func merged() async throws {
        let gh = try FakeGitHub()
        let watcher = gh.watcher()
        await watcher.update([gh.candidate()])
        _ = await watcher.tick(now: .t0)
        try gh.setView(FakeGitHub.view(state: "MERGED"))
        let events = await watcher.tick(now: .t0.plus(10))
        #expect(events == [.merged(sessionId: "s-000001", number: 42)])
    }

    @Test("the status line's PR number skips the lookup")
    func statusLineSeed() async throws {
        let gh = try FakeGitHub()
        let watcher = gh.watcher()
        await watcher.update([gh.candidate()])
        await watcher.applyStatusLine(
            sessionId: "s-000001", pr: StatusLinePullRequest(number: 42, url: nil, review: .approved))
        _ = await watcher.tick(now: .t0)
        #expect(gh.calls().first?.hasPrefix("pr view 42") == true)
    }

    @Test("missing gh disables PR features with a health hint")
    func missing() async throws {
        let watcher = PRWatcher(gh: nil, environment: [:])
        await watcher.update([PRWatcher.Candidate(sessionId: "s-000001", cwd: "/tmp", branch: "b", isIdle: true)])
        #expect(await watcher.tick(now: .t0) == [.health(.ghMissing)])
    }

    @Test("unauthenticated gh backs off for 10 minutes")
    func unauthenticated() async throws {
        let gh = try FakeGitHub(failWith: "To get started with GitHub CLI, please run:  gh auth login")
        let watcher = gh.watcher()
        await watcher.update([gh.candidate()])
        #expect(await watcher.tick(now: .t0) == [.health(.unauthenticated)])
        _ = await watcher.tick(now: .t0.plus(300))
        #expect(gh.calls().count == 1)
    }

    @Test(
        "branches that could read as flags, or default branches, are never passed to gh",
        arguments: ["-x", "--repo=evil/r", "main", "master", "", "feat; rm -rf ~", "a b"])
    func unsafeBranches(branch: String) {
        #expect(!PRWatcher.isWatchable(branch: branch))
    }

    @Test(
        "CI rollup mapping",
        arguments: [
            (#"[]"#, PRStatus.CI.none), (#"[{"status":"COMPLETED","conclusion":"SUCCESS"}]"#, .passing),
            (#"[{"status":"IN_PROGRESS","conclusion":""},{"status":"COMPLETED","conclusion":"SUCCESS"}]"#, .pending),
            (#"[{"state":"PENDING"}]"#, .pending), (#"[{"state":"ERROR"}]"#, .failing),
            (
                #"[{"status":"COMPLETED","conclusion":"SKIPPED"},{"status":"COMPLETED","conclusion":"NEUTRAL"}]"#,
                .passing
            ),
        ])
    func rollup(json: String, expected: PRStatus.CI) throws {
        let checks = try #require(try JSONValue(data: Data(json.utf8)).array)
        #expect(GitHubPR.ci(from: checks) == expected)
    }
}

@Suite("Waiting on PR")
struct WaitingOnPRTests {
    let id = "11111111-2222-4333-8444-555555555555"

    @Test("an idle session with an open PR waits on it; a merge bows, then idles")
    func waiting() {
        var reducer = StateReducer()
        reducer.applyRegistry(
            [
                RegistryScan(
                    rootId: ClaudeRoot.defaultId, rootExists: true,
                    entries: [registryEntry(sessionId: id, status: "idle")])
            ], now: .t0)
        let pr = PRStatus(number: 42, url: nil, title: "t", ci: .pending, review: .required, checkedAt: .t0)
        reducer.applyPR(sessionId: id, pr, now: .t0)
        #expect(reducer.sessions[id]?.activity == .waitingOnPR(pr))
        reducer.applyPRMerged(sessionId: id, now: .t0.plus(1))
        #expect(reducer.sessions[id]?.activity == .done)
        reducer.tick(now: .t0.plus(6))
        #expect(reducer.sessions[id]?.activity == .idle)
    }

    @Test("a busy session with a PR is still busy")
    func busy() {
        var reducer = StateReducer()
        reducer.applyRegistry(
            [
                RegistryScan(
                    rootId: ClaudeRoot.defaultId, rootExists: true,
                    entries: [registryEntry(sessionId: id, status: "busy")])
            ], now: .t0)
        reducer.applyPR(
            sessionId: id, PRStatus(number: 1, url: nil, title: "t", ci: .passing, review: .approved, checkedAt: .t0),
            now: .t0)
        #expect(reducer.sessions[id]?.activity == .thinking)
    }
}
