import Foundation
import Testing

@testable import KaishaCore

private func session(
    _ id: String, _ activity: Activity, name: String = "Payments API", cwd: String = "/work/payments-api",
    branch: String? = "feat/checkout"
) -> SessionState {
    var state = SessionState(
        id: id, rootId: "default", name: name, cwd: cwd, entrypoint: .cli, activity: activity, now: .t0)
    state.gitBranch = branch
    return state
}

private func totals(_ tokens: TokenCounts, cost: Decimal) -> UsageTotals {
    var totals = UsageTotals.zero
    totals.add(tokens, cost: cost)
    return totals
}

@Suite("Office time ledger")
struct OfficeTimeLedgerTests {
    @Test(
        "activities map to report buckets",
        arguments: [
            (Activity.coding(target: nil), OfficeTimeLedger.Bucket?.some(.working)), (.thinking, .working),
            (.compacting, .working), (.delegating(count: 2), .working), (.needsPermission(tool: nil), .needsYou),
            (.needsAnswer, .needsYou), (.idle, .idle), (.napping, .idle), (.done, .idle), (.error(nil), .blocked),
            (.rateLimited(resetsAt: nil), .blocked), (.arriving, nil), (.leaving, nil), (.unknown, nil),
        ])
    func buckets(activity: Activity, expected: OfficeTimeLedger.Bucket?) {
        #expect(OfficeTimeLedger.Bucket(activity) == expected)
    }

    @Test("time goes to the state a session was in, and long gaps aren't counted")
    func observe() {
        var ledger = OfficeTimeLedger()
        ledger.observe(
            [session("s1", .coding(target: nil)), session("s2", .idle, name: "Docs")], at: .t0, calendar: utc)
        ledger.observe(
            [session("s1", .needsPermission(tool: nil)), session("s2", .idle, name: "Docs")], at: .t0.plus(30),
            calendar: utc)
        ledger.observe([session("s1", .coding(target: nil))], at: .t0.plus(40), calendar: utc)
        ledger.observe([session("s1", .coding(target: nil))], at: .t0.plus(40 + 3_600), calendar: utc)  // asleep

        let day = ledger.day(UsageLedger.dayString(.t0, calendar: utc))
        #expect(day["s1"]?.seconds.working == 30 + OfficeTimeLedger.maxGap)
        #expect(day["s1"]?.seconds.needsYou == 10)
        #expect(day["s2"]?.seconds.idle == 40)
        #expect(day["s1"]?.name == "Payments API")
        #expect(day["s1"]?.project == "payments-api")
        #expect(day["s1"]?.branch == "feat/checkout")
        #expect(day["s1"]?.firstSeen == .t0)
        #expect(day["s1"]?.lastSeen == .t0.plus(3_640))
        #expect(day["s2"]?.lastSeen == .t0.plus(30))
    }

    @Test("survives a round trip and prunes old days")
    func persistence() throws {
        var ledger = OfficeTimeLedger()
        ledger.observe([session("s1", .coding(target: nil))], at: .t0, calendar: utc)
        ledger.observe([session("s1", .coding(target: nil))], at: .t0.plus(60), calendar: utc)
        let directory = FileManager.default.temporaryDirectory.appending(path: "kaisha-time-\(UUID().uuidString)")
        let store = OfficeTimeStore(appSupport: directory)
        store.save(ledger)
        #expect(store.load() == ledger)
        let mode = try FileManager.default.attributesOfItem(atPath: store.fileURL.path)[.posixPermissions] as? Int
        #expect(mode == 0o600)

        ledger.prune(now: .t0.plus(Double(OfficeTimeLedger.retentionDays + 2) * 86_400), calendar: utc)
        #expect(ledger.days.isEmpty)
    }
}

@Suite("Office report")
struct OfficeReportTests {
    static let date = UsageLedger.dayString(.t0, calendar: utc)

    static func sample() -> OfficeReport {
        var seconds = OfficeTimeLedger.Durations()
        seconds.working = 3 * 3_600 + 5 * 60
        seconds.needsYou = 12 * 60
        seconds.idle = 45 * 60
        let observed = OfficeTimeLedger.SessionDay(
            name: "Payments API", project: "payments-api", branch: "feat/checkout", firstSeen: .t0,
            lastSeen: .t0.plus(4 * 3_600), seconds: seconds)
        let tricky = OfficeTimeLedger.SessionDay(
            name: "=HYPERLINK(\"x\") | *bold*", project: "a,b", branch: nil, firstSeen: .t0.plus(600),
            lastSeen: .t0.plus(900), seconds: .init())
        let usage = [
            "s-paid": totals(TokenCounts(input: 1_200_000, output: 34_567), cost: Decimal(string: "12.3456") ?? 0),
            "s-ghost-000001": totals(TokenCounts(input: 1_000), cost: Decimal(string: "0.004") ?? 0),
        ]
        return OfficeReport(
            date: date, generatedAt: .t0.plus(5 * 3_600), time: ["s-paid": observed, "s-tricky": tricky],
            usage: usage,
            total: totals(TokenCounts(input: 1_201_000, output: 34_567), cost: Decimal(string: "12.35") ?? 0))
    }

    @Test("rows: observed sessions in arrival order, then unobserved ones by cost")
    func rows() {
        let report = Self.sample()
        #expect(report.rows.map(\.sessionId) == ["s-paid", "s-tricky", "s-ghost-000001"])
        #expect(report.rows[2].name == "Not observed (s-ghost-)")
        #expect(report.rows[2].firstSeen == nil)
        #expect(report.baseName == "kaisha-report-\(Self.date)")
        #expect(report.observedTime.working == 3 * 3_600 + 5 * 60)
    }

    @Test("CSV: RFC 4180 quoting, formula-injection guard, hours and money")
    func csv() throws {
        let csv = Self.sample().csv(timeZone: try #require(TimeZone(identifier: "UTC")))
        let lines = csv.components(separatedBy: "\r\n")
        #expect(lines[0] == OfficeReport.csvHeader.joined(separator: ","))
        #expect(lines[1].hasPrefix("\(Self.date),Payments API,payments-api,feat/checkout,"))
        #expect(lines[1].contains(",3.08,0.20,0.00,0.75,0.00,1200000,34567,0,0,1234567,12.3456,s-paid"))
        #expect(lines[2].contains(#","'=HYPERLINK(""x"") | *bold*","a,b","#))
        #expect(lines[3].contains(",Not observed (s-ghost-),,,,,"))
        #expect(lines[3].hasSuffix(",0.0040,s-ghost-000001"))
        #expect(csv.hasSuffix("\r\n"))
        #expect(lines.count == 5)
    }

    @Test("Markdown: summary, escaped table cells, durations")
    func markdown() throws {
        let markdown = Self.sample().markdown(timeZone: try #require(TimeZone(identifier: "UTC")))
        #expect(markdown.hasPrefix("# Office report — \(Self.date)\n"))
        #expect(markdown.contains("- **Sessions:** 3 (2 seen in the office)"))
        #expect(markdown.contains("**Working:** 3 h 05 m · **Needs you:** 12 m · **Waiting on PR:** 0 m"))
        #expect(markdown.contains("**Tokens:** 1,235,567 · **Estimated cost:** $12.35"))
        #expect(markdown.contains("| Payments API | payments-api | feat/checkout | "))
        #expect(markdown.contains("| 3 h 05 m | 12 m | 0 m | 45 m | 0 m | 1,234,567 | $12.35 |"))
        #expect(markdown.contains(#"=HYPERLINK("x") \| \*bold\*"#))
        #expect(markdown.contains("| Not observed (s-ghost-) |  |  | — |"))
    }

    @Test("an empty day still renders")
    func empty() {
        let report = OfficeReport(date: "2026-11-17", generatedAt: .t0, time: [:], usage: [:], total: .zero)
        #expect(report.markdown(timeZone: .gmt).contains("No sessions today."))
        #expect(report.csv(timeZone: .gmt) == OfficeReport.csvHeader.joined(separator: ",") + "\r\n")
    }

    @Test(
        "formatting helpers",
        arguments: [(0.0, "0 m"), (59.0, "1 m"), (3_599.0, "1 h 00 m"), (3_600.0 * 26 + 61, "26 h 01 m")])
    func duration(seconds: Double, expected: String) {
        #expect(OfficeReport.duration(seconds) == expected)
    }

    @Test("money and grouping are locale-independent")
    func numbers() {
        #expect(OfficeReport.money(Decimal(string: "12.345") ?? 0, places: 2) == "12.35")
        #expect(OfficeReport.money(Decimal(7), places: 4) == "7.0000")
        #expect(OfficeReport.grouped(1_234_567) == "1,234,567")
        #expect(OfficeReport.grouped(999) == "999")
        #expect(OfficeReport.csvText("-1") == "'-1")
        #expect(OfficeReport.csvText("plain") == "plain")
        #expect(OfficeReport.cell("a\nb|c") == #"a b\|c"#)
    }
}

@Suite("Usage per session per day")
struct UsageSessionDayTests {
    @Test("the ledger splits a session's usage by local day and keeps it across a round trip")
    func perDay() throws {
        var ledger = UsageLedger()
        let prices = try PriceTable.shipped()
        ledger.apply(delta("m1", session: "a", at: .t0), prices: prices, calendar: utc)
        ledger.apply(delta("m2", session: "a", at: .t0.plus(86_400)), prices: prices, calendar: utc)
        ledger.apply(delta("m3", session: "b", at: .t0.plus(86_400)), prices: prices, calendar: utc)
        let dayOne = UsageLedger.dayString(.t0, calendar: utc)
        let dayTwo = UsageLedger.dayString(.t0.plus(86_400), calendar: utc)
        #expect(ledger.sessionUsage(on: dayOne).keys.sorted() == ["a"])
        #expect(ledger.sessionUsage(on: dayTwo).keys.sorted() == ["a", "b"])
        #expect(ledger.sessionUsage(on: dayTwo)["a"]?.tokens.input == 1_000_000)
        #expect(ledger.total(on: dayTwo).tokens.input == 2_000_000)

        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let copy = try decoder.decode(UsageLedger.self, from: encoder.encode(ledger))
        #expect(copy == ledger)

        ledger.prune(now: .t0.plus(UsageLedger.sessionRetention + 3 * 86_400), calendar: utc)
        #expect(ledger.sessionUsage(on: dayOne).isEmpty)
    }

    @Test("ledgers saved before per-day rows existed still load")
    func backwardCompatible() throws {
        let json = #"{"schema":1,"days":[],"sessions":{}}"#
        let ledger = try JSONDecoder().decode(UsageLedger.self, from: Data(json.utf8))
        #expect(ledger.sessionDays.isEmpty)
    }
}

@Suite("Office sounds")
struct OfficeSoundsTests {
    @Test("chime when someone newly needs you; hanko when a permission request is answered")
    func cues() {
        var sounds = OfficeSounds()
        #expect(sounds.cues(for: [session("s1", .needsPermission(tool: nil))], at: .t0).isEmpty)  // launch
        #expect(sounds.cues(for: [session("s1", .running(target: nil))], at: .t0.plus(5)) == [.hanko])
        #expect(sounds.cues(for: [session("s1", .needsAnswer)], at: .t0.plus(10)) == [.chime])
        #expect(sounds.cues(for: [session("s1", .needsAnswer)], at: .t0.plus(15)).isEmpty)
        #expect(sounds.cues(for: [session("s1", .idle)], at: .t0.plus(20)).isEmpty)  // answered a question
        #expect(sounds.cues(for: [session("s1", .needsPermission(tool: nil))], at: .t0.plus(25)) == [.chime])
        #expect(sounds.cues(for: [session("s1", .leaving)], at: .t0.plus(30)).isEmpty)  // quit, not answered
    }

    @Test("a burst of changes makes one sound per cue")
    func throttle() {
        var sounds = OfficeSounds()
        _ = sounds.cues(for: [session("a", .idle), session("b", .idle)], at: .t0)
        #expect(
            sounds.cues(for: [session("a", .needsAnswer), session("b", .needsAnswer)], at: .t0.plus(1)) == [.chime])
        #expect(
            sounds.cues(
                for: [session("a", .needsAnswer), session("b", .idle), session("c", .needsAnswer)], at: .t0.plus(2)
            ).isEmpty)
        #expect(sounds.cues(for: [session("a", .idle), session("d", .needsAnswer)], at: .t0.plus(3)) == [.chime])
    }
}

@Suite("Onboarding")
struct OnboardingTests {
    @Test("needed until completed; state is a private file under Application Support")
    func state() throws {
        let directory = FileManager.default.temporaryDirectory.appending(path: "kaisha-onboarding-\(UUID().uuidString)")
        #expect(Onboarding.isNeeded(appSupport: directory))
        try Onboarding.markCompleted(appSupport: directory, now: .t0)
        #expect(!Onboarding.isNeeded(appSupport: directory))
        let file = Onboarding.stateURL(appSupport: directory)
        #expect((try FileManager.default.attributesOfItem(atPath: file.path)[.posixPermissions] as? Int) == 0o600)

        try Data(#"{"version":0,"completedAt":"2026-01-01T00:00:00Z"}"#.utf8).write(to: file)
        #expect(Onboarding.isNeeded(appSupport: directory))  // older onboarding → show the new one
        try Data("garbage".utf8).write(to: file)
        #expect(Onboarding.isNeeded(appSupport: directory))
    }

    @Test("what Kaisha reads names the real locations, ~-abbreviated")
    func sources() {
        let home = URL(fileURLWithPath: "/Users/fixture")
        let paths = Paths.resolve(environment: [:], homeDirectory: home)
        let sources = Onboarding.sources(paths: paths)
        #expect(
            sources.map(\.title) == ["Session registry", "Session status", "Transcripts", "Pull requests (optional)"])
        #expect(sources[0].location == "~/.claude/sessions/*.json")
        #expect(sources[2].location == "~/.claude/projects/**/*.jsonl")
        #expect(sources[2].detail.contains("Never your prompts"))
        #expect(Onboarding.permissions.count == 3)
    }
}
