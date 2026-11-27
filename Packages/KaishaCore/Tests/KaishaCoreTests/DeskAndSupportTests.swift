import Foundation
import Testing

@testable import KaishaCore

@Suite("Desk allocator")
struct DeskAllocatorTests {
    @Test("new sessions fill desks front-first")
    func frontFirst() {
        var desks = DeskAllocator(deskCount: 3)
        let result = desks.assign(["a", "b"], now: .t0)
        #expect(result["a"] == 0)
        #expect(result["b"] == 1)
    }

    @Test("desks are stable across reassignments and freed desks are reused")
    func stable() {
        var desks = DeskAllocator(deskCount: 3)
        _ = desks.assign(["a", "b", "c"], now: .t0)
        let second = desks.assign(["c", "a"], now: .t0.plus(1))
        #expect(second["a"] == 0)
        #expect(second["c"] == 2)
        let third = desks.assign(["c", "a", "d"], now: .t0.plus(2))
        #expect(third["d"] == 1)
    }

    @Test("overflow sessions get no desk")
    func overflow() {
        var desks = DeskAllocator(deskCount: 2)
        let result = desks.assign(["a", "b", "c"], now: .t0)
        #expect(result["c"] == .some(nil))
    }

    @Test("conflicting persisted records resolve by oldest assignment")
    func conflicts() {
        var desks = DeskAllocator(
            deskCount: 3,
            records: [
                "a": DeskRecord(deskIndex: 1, assignedAt: .t0.plus(5), lastSeenAt: .t0),
                "b": DeskRecord(deskIndex: 1, assignedAt: .t0, lastSeenAt: .t0),
            ])
        let result = desks.assign(["a", "b"], now: .t0.plus(10))
        #expect(result["b"] == 1)
        #expect(result["a"] == 0)
    }

    @Test("old records are pruned")
    func prune() {
        var desks = DeskAllocator(
            deskCount: 3, records: ["old": DeskRecord(deskIndex: 0, assignedAt: .t0, lastSeenAt: .t0)])
        _ = desks.assign(["new"], now: .t0.plus(8 * 24 * 3600))
        #expect(desks.records["old"] == nil)
        #expect(desks.records["new"]?.deskIndex == 0)
    }

    @Test("desk store round-trips with owner-only permissions")
    func store() throws {
        let temp = try TempDirectory()
        let store = DeskStore(appSupport: temp.url.appending(path: "AppSupport"))
        store.save(["a": DeskRecord(deskIndex: 3, assignedAt: .t0, lastSeenAt: .t0)])
        #expect(store.load()["a"]?.deskIndex == 3)
        let attributes = try FileManager.default.attributesOfItem(atPath: store.fileURL.path)
        #expect((attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600)
    }
}

@Suite("Paths")
struct PathsTests {
    let home = URL(fileURLWithPath: "/Users/fixture", isDirectory: true)

    @Test("defaults to ~/.claude, ~/.kaisha and Application Support")
    func defaults() {
        let paths = Paths.resolve(environment: [:], homeDirectory: home)
        #expect(paths.claudeRoots.map(\.path.path) == ["/Users/fixture/.claude"])
        #expect(paths.claudeRoots.first?.id == ClaudeRoot.defaultId)
        #expect(paths.kaishaHome.path == "/Users/fixture/.kaisha")
        #expect(paths.appSupport.path == "/Users/fixture/Library/Application Support/Kaisha")
    }

    @Test("CLAUDE_CONFIG_DIR adds a second root with a stable hashed id")
    func extraRoot() {
        let paths = Paths.resolve(environment: ["CLAUDE_CONFIG_DIR": "~/work-claude"], homeDirectory: home)
        #expect(paths.claudeRoots.count == 2)
        #expect(paths.claudeRoots[1].path.path == "/Users/fixture/work-claude")
        #expect(paths.claudeRoots[1].id.hasPrefix("root-"))
        #expect(
            paths.claudeRoots[1].id
                == Paths.resolve(environment: ["CLAUDE_CONFIG_DIR": "~/work-claude"], homeDirectory: home).claudeRoots[
                    1
                ].id)
    }

    @Test("test overrides isolate every path")
    func overrides() {
        let paths = Paths.resolve(
            environment: ["KAISHA_HOME": "/tmp/kh", "KAISHA_CLAUDE_ROOT": "/tmp/cr", "CLAUDE_CONFIG_DIR": "/ignored"],
            homeDirectory: home)
        #expect(paths.kaishaHome.path == "/tmp/kh")
        #expect(paths.appSupport.path == "/tmp/kh/AppSupport")
        #expect(paths.claudeRoots.map(\.path.path) == ["/tmp/cr"])
    }

    @Test("abbreviates the home directory")
    func abbreviate() {
        let paths = Paths.resolve(environment: [:], homeDirectory: home)
        #expect(paths.abbreviate("/Users/fixture/Projects/x") == "~/Projects/x")
        #expect(paths.abbreviate("/Users/fixturex/y") == "/Users/fixturex/y")
    }
}

@Suite("Process runner")
struct ProcessRunnerTests {
    @Test("captures stdout and exit code")
    func runs() async throws {
        let result = try await ProcessRunner().run(
            executable: URL(fileURLWithPath: "/bin/echo"), arguments: ["hi there"], environment: nil,
            currentDirectory: nil, timeout: .seconds(5))
        #expect(result.exitCode == 0)
        #expect(String(bytes: result.stdout, encoding: .utf8) == "hi there\n")
        #expect(!result.timedOut)
    }

    @Test("arguments are passed verbatim, never through a shell")
    func noShell() async throws {
        let result = try await ProcessRunner().run(
            executable: URL(fileURLWithPath: "/bin/echo"), arguments: ["$(whoami); `id`"], environment: nil,
            currentDirectory: nil, timeout: .seconds(5))
        #expect(String(bytes: result.stdout, encoding: .utf8) == "$(whoami); `id`\n")
    }

    @Test("times out long-running processes")
    func timeout() async throws {
        let result = try await ProcessRunner().run(
            executable: URL(fileURLWithPath: "/bin/sleep"), arguments: ["5"], environment: nil,
            currentDirectory: nil, timeout: .milliseconds(200))
        #expect(result.timedOut)
    }

    @Test("a child that ignores SIGTERM is killed after the grace period")
    func killsAfterGrace() async throws {
        let started = ContinuousClock.now
        let result = try await ProcessRunner(killGrace: .milliseconds(300)).run(
            executable: URL(fileURLWithPath: "/bin/sh"), arguments: ["-c", "trap '' TERM; while :; do :; done"],
            environment: nil, currentDirectory: nil, timeout: .milliseconds(200))
        #expect(result.timedOut)
        #expect(result.exitCode == SIGKILL)
        #expect(ContinuousClock.now - started < .seconds(3))
    }

    @Test("reports launch failures")
    func launchFailure() async {
        await #expect(throws: ProcessRunnerError.self) {
            _ = try await ProcessRunner().run(
                executable: URL(fileURLWithPath: "/nonexistent/claude"), arguments: [], environment: nil,
                currentDirectory: nil, timeout: .seconds(1))
        }
    }
}

@Suite("CLI locator and widget snapshot")
struct MiscTests {
    @Test("finds claude on PATH")
    func locator() throws {
        let temp = try TempDirectory()
        let bin = temp.url.appending(path: "bin")
        try temp.write(Data("#!/bin/sh\n".utf8), to: "bin/claude")
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o755], ofItemAtPath: bin.appending(path: "claude").path)
        let found = ClaudeCLILocator().locate(environment: ["PATH": bin.path], home: temp.url)
        #expect(found?.path == bin.appending(path: "claude").path)
    }

    @Test("widget snapshot round-trips and carries no paths")
    func widgetSnapshot() throws {
        let snapshot = WidgetSnapshot(
            generatedAt: .t0, needsYou: 1,
            desks: [.init(deskIndex: 0, label: "Alpha", activityCode: "needsPermission", since: .t0)])
        let data = try snapshot.encoded()
        #expect(WidgetSnapshot.decode(data) == snapshot)
        #expect(!(String(bytes: data, encoding: .utf8) ?? "/Users").contains("/Users"))
    }

    @Test("widget snapshot lists needs-you sessions first with readable labels, including the break room")
    func widgetOrdering() throws {
        func session(_ id: String, _ name: String, _ activity: Activity, desk: Int?) -> SessionState {
            var state = SessionState(
                id: id, rootId: "default", name: name, cwd: "/p/\(name)", entrypoint: .cli, activity: activity, now: .t0
            )
            state.deskIndex = desk
            return state
        }
        let office = OfficeSnapshot(
            seated: [
                session("aaaaaaaa-0001", "Alpha", .thinking, desk: 0),
                session("aaaaaaaa-0002", "Beta", .idle, desk: 1),
            ],
            overflow: [session("aaaaaaaa-0003", "Gamma", .needsAnswer, desk: nil)],
            needsYouCount: 1, health: SourceHealth(), generatedAt: .t0)

        let snapshot = WidgetSnapshot(office: office)

        #expect(snapshot.desks.map(\.label) == ["Gamma", "Alpha", "Beta"])
        let first = try #require(snapshot.desks.first)
        #expect(first.needsYou == true)
        #expect(first.deskIndex == -1)
        #expect(first.activityLabel == "Has a question for you")
    }

    @Test("older snapshots without the new optional fields still decode")
    func widgetBackwardCompatible() {
        let old =
            #"{"schema":1,"generatedAt":"2026-11-16T00:00:00Z","needsYou":0,"desks":["#
            + #"{"deskIndex":0,"label":"A","activityCode":"idle","since":"2026-11-16T00:00:00Z"}]}"#
        let decoded = WidgetSnapshot.decode(Data(old.utf8))
        #expect(decoded?.desks.first?.needsYou == nil)
        #expect(decoded?.desks.first?.label == "A")
    }

    @Test("validators", arguments: ["/dev/ttys003", "/dev/ttys12"])
    func ttyValid(value: String) { #expect(Validate.isTTYPath(value)) }

    @Test("validators reject injection", arguments: ["/dev/ttys003; rm -rf ~", "/dev/tty", "ttys001", "/dev/ttys"])
    func ttyInvalid(value: String) { #expect(!Validate.isTTYPath(value)) }
}

@Suite("Pinned desks")
struct PinnedDeskTests {
    @Test("a pinned session gets its desk; others avoid it while other desks are free")
    func pins() {
        var desks = DeskAllocator(deskCount: 3)
        let first = desks.assign(["other"], now: .t0, preferred: ["kaisha": 0])
        #expect(first["other"] == 1)
        let second = desks.assign(["other", "kaisha"], now: .t0.plus(1), preferred: ["kaisha": 0])
        #expect(second["kaisha"] == 0)
    }

    @Test("pinned desks are still used when nothing else is free")
    func full() {
        var desks = DeskAllocator(deskCount: 2)
        let result = desks.assign(["a", "b"], now: .t0, preferred: ["absent": 0])
        #expect(Set(result.values.compactMap { $0 }) == [0, 1])
    }
}

@Suite("kaisha:// URLs")
struct KaishaURLTests {
    @Test(
        "valid commands parse; anything else is ignored",
        arguments: [
            ("kaisha://focus?session=11111111-2222-4333-8444-555555555555", true), ("kaisha://open", true),
            ("kaisha://settings/enhanced", true), ("kaisha://focus?session=../../etc", false),
            ("kaisha://focus", false), ("kaisha://delete?all=1", false), ("https://focus?session=abcdefgh", false),
        ])
    func parse(text: String, valid: Bool) throws {
        #expect((KaishaURL.parse(try #require(URL(string: text))) != nil) == valid)
    }

    @Test("settings tabs are allow-listed; focus URLs round-trip")
    func details() throws {
        #expect(KaishaURL.parse(try #require(URL(string: "kaisha://settings/enhanced"))) == .settings(tab: "enhanced"))
        #expect(KaishaURL.parse(try #require(URL(string: "kaisha://settings/evil"))) == .settings(tab: nil))
        let url = try #require(KaishaURL.focus("11111111-2222-4333-8444-555555555555"))
        #expect(KaishaURL.parse(url) == .focus(sessionId: "11111111-2222-4333-8444-555555555555"))
    }
}

@Suite("Widget snapshot v1 extras")
struct WidgetSnapshotExtrasTests {
    @Test("carries session ids, usage and generic labels — never targets or paths")
    func extras() throws {
        var session = SessionState(
            id: "aaaaaaaa-0001", rootId: "default", name: "Alpha", cwd: "/Users/fixture/secret-client",
            entrypoint: .cli, activity: .coding(target: "secret_config.ts"), now: .t0)
        session.deskIndex = 0
        let limits = PlanLimits(
            rootId: "default", capturedAt: .t0, fiveHour: .init(usedPercentage: 40, resetsAt: .t0.plus(60)),
            sevenDay: nil)
        let office = OfficeSnapshot(
            seated: [session], overflow: [], needsYouCount: 0, health: SourceHealth(),
            usage: UsageSummary(today: UsageTotals(tokens: TokenCounts(input: 5), costUSD: 2)), limits: limits,
            generatedAt: .t0)
        let snapshot = WidgetSnapshot(office: office)
        let text = String(bytes: try snapshot.encoded(), encoding: .utf8) ?? ""
        #expect(!text.contains("secret"))
        #expect(snapshot.desks.first?.sessionId == "aaaaaaaa-0001")
        #expect(snapshot.desks.first?.activityLabel == "Coding")
        #expect(snapshot.usage?.fiveHourPct == 40)
        #expect(snapshot.usage?.todayCostUSD == 2)
        #expect(WidgetSnapshot.decode(try snapshot.encoded()) == snapshot)
    }
}

@Suite("Diagnostics")
struct DiagnosticsTests {
    @Test("the log keeps the last 200 events and buckets time to notice")
    func log() {
        var log = DiagnosticsLog()
        for index in 0..<250 {
            log.record(.hook, kind: "PreToolUse", session: "abcdef12-3456", at: .t0.plus(Double(index)))
        }
        #expect(log.events.count == 200)
        #expect(log.events.first?.session == "abcdef12")
        log.recordNotice(0.05)
        log.recordNotice(0.7)
        log.recordNotice(5)
        #expect(log.noticeBuckets == [1, 0, 0, 1, 0, 1])
    }

    @Test("the copied report has no session names, paths or targets")
    func redacted() {
        var session = SessionState(
            id: "aaaaaaaa-0001", rootId: "default", name: "Secret Client Project", cwd: "/Users/fixture/secret",
            entrypoint: .cli, activity: .coding(target: "secret.ts"), now: .t0)
        session.toolTarget = "secret.ts"
        var log = DiagnosticsLog()
        log.record(.hook, kind: "PreToolUse", session: session.id, tool: "Edit", at: .t0)
        let report = DiagnosticsSnapshot(
            health: SourceHealth(), log: log, ingest: nil, sessions: [session], generatedAt: .t0
        ).report(appVersion: "0.1.0", osVersion: "27.2")
        #expect(!report.lowercased().contains("secret"))
        #expect(!report.contains("/Users"))
        #expect(report.contains("PreToolUse Edit #aaaaaaaa"))
    }
}
