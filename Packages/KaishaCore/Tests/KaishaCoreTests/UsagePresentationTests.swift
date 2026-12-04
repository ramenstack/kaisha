import Foundation
import Testing

@testable import KaishaCore

@Suite("Time card")
struct TimeCardTests {
    let posix = Locale(identifier: "en_GB")

    func limits(
        five: Double?, week: Double?, captured: Date = .t0, source: PlanLimits.Source = .statusLine
    ) -> PlanLimits {
        PlanLimits(
            rootId: "default", capturedAt: captured,
            fiveHour: five.map { .init(usedPercentage: $0, resetsAt: .t0.plus(2 * 3600 + 14 * 60)) },
            sevenDay: week.map { .init(usedPercentage: $0, resetsAt: .t0.plus(3 * 86400)) }, source: source)
    }

    @Test("bars, levels and countdowns")
    func bars() {
        let card = TimeCard.make(
            limits: limits(five: 83.4, week: 21), enhancedModeOn: true, now: .t0, calendar: utc, locale: posix)
        #expect(card.state == .available)
        #expect(card.asOf == nil)
        #expect(card.bars.map(\.title) == ["5-hour", "Weekly"])
        #expect(card.bars[0].percentText == "83%")
        #expect(card.bars[0].level == .warning)
        #expect(card.bars[0].resetText == "resets 19:40 · in 2h 14m")
        #expect(card.bars[1].level == .normal)
        #expect(card.bars[1].resetText == "resets Thu 17:26 · in 3d 0h 0m")
    }

    @Test("95% and over is critical; minutes under an hour")
    func critical() {
        var reading = limits(five: 97, week: nil)
        reading.fiveHour?.resetsAt = .t0.plus(42 * 60 + 5)
        let card = TimeCard.make(limits: reading, enhancedModeOn: true, now: .t0, calendar: utc, locale: posix)
        #expect(card.bars.first?.level == .critical)
        #expect(card.bars.first?.resetText == "resets 18:08 · in 42m")
    }

    struct ResetCase: Sendable, CustomTestStringConvertible {
        var after: TimeInterval
        var expected: String
        var testDescription: String { expected }
    }

    // `.t0` is Monday 17:26:40 UTC.
    @Test(
        "reset time and time left: today, later this week, a week or more away",
        arguments: [
            ResetCase(after: 20, expected: "resets 17:27 · in 1m"),
            ResetCase(after: 59 * 60 + 59, expected: "resets 18:26 · in 59m"),
            ResetCase(after: 3600, expected: "resets 18:26 · in 1h 0m"),
            ResetCase(after: 6 * 3600 + 33 * 60, expected: "resets 23:59 · in 6h 33m"),
            ResetCase(after: 6 * 3600 + 34 * 60, expected: "resets Tue 0:00 · in 6h 34m"),
            ResetCase(after: 86400 + 5 * 3600 + 30 * 60, expected: "resets Tue 22:56 · in 1d 5h 30m"),
            ResetCase(after: 6 * 86400 + 6 * 3600, expected: "resets Sun 23:26 · in 6d 6h 0m"),
            ResetCase(after: 6 * 86400 + 7 * 3600, expected: "resets 23 Nov 0:26 · in 6d 7h 0m"),
            ResetCase(after: 9 * 86400, expected: "resets 25 Nov 17:26 · in 9d 0h 0m"),
        ])
    func resetText(_ reset: ResetCase) {
        #expect(TimeCard.countdown(to: .t0.plus(reset.after), now: .t0, calendar: utc, locale: posix) == reset.expected)
    }

    @Test("12-hour locales get their own time style")
    func twelveHour() {
        let english = Locale(identifier: "en_US")
        #expect(
            TimeCard.countdown(to: .t0.plus(2 * 3600 + 14 * 60), now: .t0, calendar: utc, locale: english)
                == "resets 7:40\u{202F}PM · in 2h 14m")
    }

    @Test("a reset decades away can't trap")
    func farFuture() {
        let text = TimeCard.countdown(to: .t0.plus(2e9), now: .t0, calendar: utc, locale: posix)
        #expect(text.hasSuffix("· in 11574d 1h 46m"))
    }

    @Test("stale readings say 'as of'; reset windows show no fraction")
    func staleAndReset() {
        let stale = TimeCard.make(
            limits: limits(five: 50, week: 10, captured: .t0.plus(-20 * 60)), enhancedModeOn: true, now: .t0,
            calendar: utc, locale: posix)
        #expect(stale.asOf == "as of 17:06")
        let reset = TimeCard.make(
            limits: limits(five: 50, week: 10), enhancedModeOn: true, now: .t0.plus(3 * 3600), calendar: utc,
            locale: posix)
        #expect(reset.bars.first?.fraction == nil)
        #expect(reset.bars.first?.resetText == "reset")
    }

    @Test("without limits: the way to get them, or waiting for data")
    func empty() {
        #expect(TimeCard.make(limits: nil, enhancedModeOn: false, now: .t0).state == .noSource(enhancedModeOn: false))
        #expect(TimeCard.make(limits: nil, enhancedModeOn: true, now: .t0).state == .waitingForData)
    }

    enum Reading: Sendable { case none, windowsGone, bars }
    enum Check: Sendable { case off, on, running, failed }

    struct StateCase: Sendable, CustomTestStringConvertible {
        let reading: Reading
        let enhanced: Bool
        let terminal: Bool
        var check: Check = .off
        let expected: TimeCard.State
        var testDescription: String {
            "\(reading), Enhanced \(enhanced), terminal \(terminal), checks \(check) → \(expected)"
        }
    }

    @Test(
        "which state the card shows",
        arguments: [
            StateCase(reading: .none, enhanced: false, terminal: false, expected: .noSource(enhancedModeOn: false)),
            StateCase(reading: .none, enhanced: false, terminal: true, expected: .noSource(enhancedModeOn: false)),
            StateCase(reading: .none, enhanced: true, terminal: true, expected: .waitingForData),
            StateCase(reading: .none, enhanced: true, terminal: false, expected: .noSource(enhancedModeOn: true)),
            StateCase(
                reading: .windowsGone, enhanced: true, terminal: false, expected: .noSource(enhancedModeOn: true)),
            StateCase(reading: .windowsGone, enhanced: true, terminal: true, expected: .waitingForData),
            StateCase(reading: .bars, enhanced: true, terminal: false, expected: .available),
            // Limit checks (ADR-0007) need neither Enhanced Mode nor a terminal session.
            StateCase(reading: .none, enhanced: false, terminal: false, check: .on, expected: .waitingForCheck),
            StateCase(reading: .none, enhanced: true, terminal: true, check: .on, expected: .waitingForCheck),
            StateCase(reading: .none, enhanced: false, terminal: false, check: .running, expected: .checking),
            StateCase(reading: .none, enhanced: false, terminal: false, check: .failed, expected: .checkFailed("Busy")),
            StateCase(reading: .windowsGone, enhanced: false, terminal: false, check: .running, expected: .checking),
            // An older reading stays on the card when a later check fails.
            StateCase(reading: .bars, enhanced: false, terminal: false, check: .failed, expected: .available),
        ])
    func state(_ row: StateCase) {
        let reading: PlanLimits? =
            switch row.reading {
            case .none: nil
            case .windowsGone: limits(five: nil, week: nil)
            case .bars: limits(five: 40, week: 10)
            }
        let check: LimitsCheckStatus =
            switch row.check {
            case .off: LimitsCheckStatus()
            case .on: LimitsCheckStatus(enabled: true)
            case .running: LimitsCheckStatus(enabled: true, running: true)
            case .failed: LimitsCheckStatus(enabled: true, lastError: "Busy")
            }
        let card = TimeCard.make(
            limits: reading, enhancedModeOn: row.enhanced, terminalSessionOpen: row.terminal, check: check, now: .t0,
            calendar: utc, locale: posix)
        #expect(card.state == row.expected)
    }

    @Test("a checked reading says when; a running check says so")
    func footnotes() {
        let on = LimitsCheckStatus(enabled: true)
        func footnote(_ reading: PlanLimits, _ check: LimitsCheckStatus = LimitsCheckStatus(enabled: true)) -> String? {
            TimeCard.make(limits: reading, enhancedModeOn: false, check: check, now: .t0, calendar: utc, locale: posix)
                .footnote
        }
        #expect(footnote(limits(five: 30, week: 10, captured: .t0.plus(-60), source: .check), on) == "Checked 17:25")
        let stale = limits(five: 30, week: 10, captured: .t0.plus(-20 * 60), source: .check)
        #expect(footnote(stale) == "From a limit check")
        #expect(footnote(limits(five: 30, week: 10)) == nil)
        let running = LimitsCheckStatus(enabled: true, running: true)
        #expect(footnote(limits(five: 30, week: 10), running) == "Checking plan limits…")
    }

    @Test("a refresh that came too soon says when the next check may run, until then")
    func nextCheck() {
        func card(_ reading: PlanLimits?, _ check: LimitsCheckStatus, now: Date = .t0) -> TimeCard {
            TimeCard.make(limits: reading, enhancedModeOn: false, check: check, now: now, calendar: utc, locale: posix)
        }
        let refused = LimitsCheckStatus(enabled: true, lastAttempt: .t0.plus(-60), nextCheckAt: .t0.plus(14 * 60))
        let checked = limits(five: 30, week: 10, captured: .t0.plus(-60), source: .check)
        #expect(card(checked, refused).footnote == "Checked 17:25 · next check after 17:40")
        #expect(card(limits(five: 30, week: 10), refused).footnote == "Next limit check after 17:40")
        // An empty card says it under its note.
        let failed = LimitsCheckStatus(enabled: true, lastError: "Busy", nextCheckAt: .t0.plus(14 * 60))
        let empty = card(nil, failed)
        #expect(empty.state == .checkFailed("Busy"))
        #expect(empty.footnote == "Next limit check after 17:40")
        // Once that time comes, or while a check runs, it's gone.
        #expect(card(checked, refused, now: .t0.plus(14 * 60)).footnote == "Checked 17:25")
        var running = refused
        running.running = true
        #expect(card(checked, running).footnote == "Checking plan limits…")
        #expect(card(checked, running).isChecking)
        #expect(!card(checked, refused).isChecking)
    }

    struct HostCase: Sendable, CustomTestStringConvertible {
        let entrypoint: String?
        let kind: String?
        let runs: Bool
        var testDescription: String { "\(entrypoint ?? "nil") \(kind ?? "nil") → \(runs)" }
    }

    @Test(
        "only interactive terminal sessions run the status line",
        arguments: [
            HostCase(entrypoint: "cli", kind: "interactive", runs: true),
            HostCase(entrypoint: "cli", kind: nil, runs: true),
            HostCase(entrypoint: "cli", kind: "background", runs: false),
            HostCase(entrypoint: "claude-desktop", kind: "interactive", runs: false),
            HostCase(entrypoint: "claude-vscode", kind: "interactive", runs: false),
            HostCase(entrypoint: nil, kind: nil, runs: false),
        ])
    func runsStatusLine(_ row: HostCase) {
        var session = SessionState(
            id: "s-host-0001", rootId: "default", name: "Host", cwd: "/tmp/host",
            entrypoint: Entrypoint(raw: row.entrypoint), activity: .idle, now: .t0)
        session.kind = row.kind
        #expect(session.runsStatusLine == row.runs)
    }
}

@Suite("Expense slip")
struct ExpenseSlipTests {
    @Test("formats money, tokens and model names")
    func formatting() {
        #expect(ExpenseSlip.money(Decimal(string: "123.454385935") ?? 0) == "$123.45")
        #expect(ExpenseSlip.money(Decimal(string: "0.004") ?? 0) == "<$0.01")
        #expect(ExpenseSlip.money(0) == "$0.00")
        #expect(ExpenseSlip.tokens(950) == "950")
        #expect(ExpenseSlip.tokens(12_400) == "12.4K")
        #expect(ExpenseSlip.tokens(312_345_678) == "312M")
        #expect(ExpenseSlip.tokens(1_200_000_000) == "1.2B")
        #expect(ExpenseSlip.modelName("claude-opus-5-5") == "Opus 5.5")
        #expect(ExpenseSlip.modelName("claude-haiku-4-5-20251001") == "Haiku 4.5")
        #expect(ExpenseSlip.modelName("claude-fable-5") == "Fable 5")
        #expect(ExpenseSlip.modelName("unknown") == "Unknown")
    }

    @Test("today, 7 days, top models, sessions by cost, and the estimate note")
    func slip() throws {
        var ledger = UsageLedger()
        let prices = try PriceTable.shipped()
        ledger.apply(delta("a", session: "s-aaaaaa01"), prices: prices, calendar: utc)
        ledger.apply(delta("b", model: "mystery-1", session: "s-aaaaaa01"), prices: prices, calendar: utc)
        let summary = ledger.summary(now: .t0, calendar: utc, isComplete: false)
        var session = SessionState(
            id: "s-aaaaaa01", rootId: "default", name: "Alpha", cwd: "/p", entrypoint: .cli, activity: .idle, now: .t0)
        session.usage = summary.bySession["s-aaaaaa01"]
        let slip = ExpenseSlip.make(usage: summary, sessions: [session])
        #expect(slip.today == .init(title: "Today", cost: "$4.00", tokens: "2M"))
        #expect(slip.models.first?.title == "Opus 5.5")
        #expect(slip.sessions == [.init(id: "s-aaaaaa01", title: "Alpha", cost: "$4.00", tokens: "2M")])
        #expect(
            slip.note == "API-equivalent estimate · still counting recent transcripts · 1M tokens from unpriced models")
    }

    @Test(
        "token counts round to the nearest unit and roll over at 1000",
        arguments: [
            (950, "950"), (1000, "1K"), (12_400, "12.4K"), (999_499, "999K"), (999_950, "1M"), (1_000_000, "1M"),
            (2_000_000, "2M"), (312_345_678, "312M"), (999_950_000, "1B"), (1_200_000_000, "1.2B"),
            (1_500_000_000_000, "1500B"),
        ] as [(Int64, String)])
    func tokenRounding(value: Int64, expected: String) {
        #expect(ExpenseSlip.tokens(value) == expected)
    }

    @Test(
        "model names, current and old-style ids",
        arguments: [
            ("claude-opus-5-5", "Opus 5.5"), ("claude-haiku-4-5-20251001", "Haiku 4.5"), ("claude-fable-5", "Fable 5"),
            ("unknown", "Unknown"), ("mystery-1", "Mystery 1"), ("CLAUDE-SONNET-5-5", "Sonnet 5.5"),
            ("claude-opus-4-5@20251101", "Opus 4.5"), ("claude-3-5-sonnet-20241022", "Sonnet 3.5"),
            ("claude-3-opus-20240229", "Opus 3"), ("claude-3-7-sonnet-latest", "Sonnet 3.7 latest"),
            ("us.anthropic.claude-3-5-haiku-20241022-v1:0", "Haiku 3.5"), ("claude-2.1", "Claude 2.1"),
        ])
    func modelNames(id: String, expected: String) {
        #expect(ExpenseSlip.modelName(id) == expected)
    }

    @Test("one line per model, however the transcripts spell its id")
    func oneLinePerModel() throws {
        var ledger = UsageLedger()
        let prices = try PriceTable.shipped()
        for (key, model) in [
            ("a", "claude-haiku-4-5"), ("b", "claude-haiku-4-5-20251001"), ("c", "us.anthropic.claude-haiku-4-5-v1:0"),
        ] {
            ledger.apply(delta(key, model: model), prices: prices, calendar: utc)
        }
        let summary = ledger.summary(now: .t0, calendar: utc, isComplete: true)
        #expect(summary.byModel.map(\.model) == ["claude-haiku-4-5"])
        #expect(summary.byModel.first?.totals.tokens.input == 3_000_000)
        #expect(summary.byModel.first?.totals.costUSD == 3)
        let slip = ExpenseSlip.make(usage: summary, sessions: [])
        #expect(slip.models == [.init(id: "claude-haiku-4-5", title: "Haiku 4.5", cost: "$3.00", tokens: "3M")])
    }

    @Test(
        "model lines with the same cost and tokens come out by id, in any insertion order",
        arguments: [
            ["claude-sonnet-4-6", "claude-sonnet-4-5", "mystery-b", "mystery-a"],
            ["mystery-a", "claude-sonnet-4-5", "mystery-b", "claude-sonnet-4-6"],
            ["mystery-b", "claude-sonnet-4-6", "mystery-a", "claude-sonnet-4-5"],
        ])
    func modelTies(insertionOrder: [String]) throws {
        var ledger = UsageLedger()
        let prices = try PriceTable.shipped()
        for model in insertionOrder { ledger.apply(delta(model, model: model), prices: prices, calendar: utc) }
        let summary = ledger.summary(now: .t0, calendar: utc, isComplete: true)
        // Sonnet 4.5 and 4.6 cost the same ($3 a million input); the unpriced pair ties at $0.
        #expect(summary.byModel.map(\.model) == ["claude-sonnet-4-5", "claude-sonnet-4-6", "mystery-a", "mystery-b"])
    }

    @Test("session lines have unique ids even when names repeat, and ties come out by name, then id")
    func sessionLines() throws {
        var ledger = UsageLedger()
        let prices = try PriceTable.shipped()
        let ids = ["s-cccccc03", "s-aaaaaa01", "s-bbbbbb02", "s-dddddd04"]
        for id in ids { ledger.apply(delta(id, session: id), prices: prices, calendar: utc) }
        let summary = ledger.summary(now: .t0, calendar: utc, isComplete: true)
        let names = ["s-aaaaaa01": "Same", "s-bbbbbb02": "Same", "s-cccccc03": "Alpha", "s-dddddd04": "Same"]
        let sessions = ids.map { id in
            var session = SessionState(
                id: id, rootId: "default", name: names[id] ?? "", cwd: "/p", entrypoint: .cli, activity: .idle,
                now: .t0)
            session.usage = summary.bySession[id]
            return session
        }
        let slip = ExpenseSlip.make(usage: summary, sessions: sessions)
        #expect(slip.sessions.map(\.id) == ["s-cccccc03", "s-aaaaaa01", "s-bbbbbb02", "s-dddddd04"])
        #expect(Set(slip.sessions.map(\.id)).count == slip.sessions.count)
    }
}

@Suite("Limit thresholds")
struct LimitThresholdTests {
    func reading(_ five: Double, resets: Date = .t0.plus(3600)) -> PlanLimits {
        PlanLimits(
            rootId: "default", capturedAt: .t0, fiveHour: .init(usedPercentage: five, resetsAt: resets), sevenDay: nil)
    }

    @Test("80% then 95% each fire once per window")
    func once() {
        var thresholds = LimitThresholds()
        #expect(thresholds.evaluate(reading(70), now: .t0).isEmpty)
        #expect(thresholds.evaluate(reading(81), now: .t0).map(\.level) == [80])
        #expect(thresholds.evaluate(reading(85), now: .t0).isEmpty)
        #expect(thresholds.evaluate(reading(96), now: .t0).map(\.level) == [95])
        #expect(thresholds.evaluate(reading(99), now: .t0).isEmpty)
    }

    @Test("jumping past both fires only the higher one; a new window fires again")
    func jumpAndNewWindow() {
        var thresholds = LimitThresholds()
        #expect(thresholds.evaluate(reading(97), now: .t0).map(\.level) == [95])
        #expect(thresholds.evaluate(reading(82), now: .t0).isEmpty)
        let next = reading(82, resets: .t0.plus(5 * 3600 + 3600))
        #expect(thresholds.evaluate(next, now: .t0.plus(2 * 3600)).map(\.level) == [80])
    }

    @Test("survives a restart")
    func codable() throws {
        var thresholds = LimitThresholds()
        _ = thresholds.evaluate(reading(90), now: .t0)
        var reloaded = try JSONDecoder().decode(LimitThresholds.self, from: try JSONEncoder().encode(thresholds))
        #expect(reloaded.evaluate(reading(91), now: .t0).isEmpty)
    }

    @Test("the notification says when the window resets and how long until then")
    func notificationBody() {
        var thresholds = LimitThresholds()
        let crossing = thresholds.evaluate(reading(83, resets: .t0.plus(2 * 3600 + 14 * 60)), now: .t0)[0]
        let locale = Locale(identifier: "en_GB")
        #expect(
            thresholds.notificationBody(for: crossing, now: .t0, calendar: utc, locale: locale)
                == "You've used 83% of your 5-hour limit. It resets at 19:40, in 2h 14m.")
        var unknown = crossing
        unknown.resetsAt = nil
        #expect(
            thresholds.notificationBody(for: unknown, now: .t0, calendar: utc, locale: locale)
                == "You've used 83% of your 5-hour limit.")
    }
}
