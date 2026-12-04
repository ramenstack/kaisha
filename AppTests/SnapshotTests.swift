import KaishaCore
import SwiftUI
import XCTest

@testable import Kaisha

/// Snapshot suite: every SwiftUI surface and the office scene, light and dark (see `Snapshot`).
/// Inputs are fixed (dates, UTC, en_US_POSIX), so renders are deterministic on one macOS release.
@MainActor
final class SnapshotTests: XCTestCase {
    static let now = Date(timeIntervalSince1970: 1_794_850_000)
    static let utc: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    static let locale = Locale(identifier: "en_US_POSIX")

    static func paths() -> Paths {
        let temp = FileManager.default.temporaryDirectory.appending(path: "kaisha-snapshots-\(UUID().uuidString)")
        let home = URL(fileURLWithPath: "/Users/test", isDirectory: true)
        return Paths(
            kaishaHome: temp, appSupport: temp.appending(path: "AppSupport"),
            claudeRoots: [ClaudeRoot.make(path: home.appending(path: ".claude"), isDefault: true)],
            homeDirectory: home)
    }

    static let limits = PlanLimits(
        rootId: "default", capturedAt: now,
        fiveHour: .init(usedPercentage: 83, resetsAt: now.addingTimeInterval(2 * 3_600 + 14 * 60)),
        sevenDay: .init(usedPercentage: 21, resetsAt: now.addingTimeInterval(3 * 86_400)))

    func testTimeCard() async throws {
        let card = TimeCard.make(
            limits: Self.limits, enhancedModeOn: true, now: Self.now, calendar: Self.utc,
            locale: Self.locale)
        try await Snapshot.assert("time-card", size: CGSize(width: 340, height: 150)) {
            TimeCardView(card: card, onRefresh: {}).padding(10)
        }
    }

    func testTimeCardWithoutEnhancedMode() async throws {
        let card = TimeCard.make(
            limits: nil, enhancedModeOn: false, now: Self.now, calendar: Self.utc,
            locale: Self.locale)
        try await Snapshot.assert("time-card-off", size: CGSize(width: 340, height: 110)) {
            TimeCardView(card: card, onTurnOnChecks: {}, onRefresh: {}).padding(10)
        }
    }

    func testTimeCardWithoutTerminalSession() async throws {
        let card = TimeCard.make(
            limits: nil, enhancedModeOn: true, terminalSessionOpen: false, now: Self.now, calendar: Self.utc,
            locale: Self.locale)
        try await Snapshot.assert("time-card-no-terminal", size: CGSize(width: 340, height: 110)) {
            TimeCardView(card: card, onTurnOnChecks: {}, onRefresh: {}).padding(10)
        }
    }

    /// A reading from a limit check (ADR-0007) says when it was checked.
    func testTimeCardFromLimitCheck() async throws {
        var limits = Self.limits
        limits.source = .check
        let card = TimeCard.make(
            limits: limits, enhancedModeOn: false, terminalSessionOpen: false,
            check: LimitsCheckStatus(enabled: true), now: Self.now, calendar: Self.utc, locale: Self.locale)
        try await Snapshot.assert("time-card-checked", size: CGSize(width: 340, height: 165)) {
            TimeCardView(card: card, onRefresh: {}).padding(10)
        }
    }

    /// A refresh within 15 minutes of the last check says when the next one may run.
    func testTimeCardRefreshTooSoon() async throws {
        var limits = Self.limits
        limits.source = .check
        limits.capturedAt = Self.now.addingTimeInterval(-60)
        let check = LimitsCheckStatus(
            enabled: true, lastAttempt: limits.capturedAt, nextCheckAt: Self.now.addingTimeInterval(14 * 60))
        let card = TimeCard.make(
            limits: limits, enhancedModeOn: false, terminalSessionOpen: false, check: check, now: Self.now,
            calendar: Self.utc, locale: Self.locale)
        try await Snapshot.assert("time-card-too-soon", size: CGSize(width: 340, height: 165)) {
            TimeCardView(card: card, onRefresh: {}).padding(10)
        }
    }

    func testTimeCardCheckFailed() async throws {
        let card = TimeCard.make(
            limits: nil, enhancedModeOn: false, terminalSessionOpen: false,
            check: LimitsCheckStatus(enabled: true, lastError: "Claude Code isn't logged in"), now: Self.now,
            calendar: Self.utc, locale: Self.locale)
        try await Snapshot.assert("time-card-check-failed", size: CGSize(width: 340, height: 90)) {
            TimeCardView(card: card, onRefresh: {}).padding(10)
        }
    }

    func testPromptCacheLine() async throws {
        let cache = PromptCache(refreshedAt: Self.now, ttl: PromptCache.oneHour)
        let frames = [52 * 60.0, 42, 0].map { left in
            CacheCountdown.make(cache, now: cache.expiresAt.addingTimeInterval(-left))
        }
        try await Snapshot.assert("prompt-cache", size: CGSize(width: 240, height: 84)) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(frames, id: \.text) { PromptCacheLabel(countdown: $0) }
            }
            .padding(10)
        }
    }

    func testOnboardingPages() async throws {
        let store = Store(paths: Self.paths())
        for page in OnboardingView.Page.allCases {
            try await Snapshot.assert("onboarding-\(page.rawValue + 1)", size: CGSize(width: 560, height: 620)) {
                OnboardingView(store: store, onReviewEnhancedMode: {}, onFinish: {}, page: page)
            }
        }
    }

    func testOfficeScene() async throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Simulator/all-states.json")
        let timeline = try SimulatorTimeline.parse(Data(contentsOf: url))
        let scene = OfficeScene()
        // Pinned: the scene's update loop would otherwise repaint the sky from the real clock.
        scene.skyCalendar = Self.utc
        scene.pinnedSkyDate = Self.utc.date(bySettingHour: 12, minute: 0, second: 0, of: Self.now) ?? Self.now
        scene.apply(timeline.snapshot(at: 30, now: Self.now), reduceMotion: true)
        try await Snapshot.assertScene("office-all-states", scene: scene)
    }

    /// Every desk, the break room and the waiting room full, each desk showing the widest bubble
    /// (a pending PR) under a 14-character plate.
    func testOfficeSceneFullHouse() async throws {
        let timeline = try OfficeOverlapTests.timeline("full-house")
        let scene = OfficeScene()
        scene.skyCalendar = Self.utc
        scene.pinnedSkyDate = Self.utc.date(bySettingHour: 12, minute: 0, second: 0, of: Self.now) ?? Self.now
        scene.apply(timeline.snapshot(at: 49, now: Self.now), reduceMotion: true)
        try await Snapshot.assertScene("office-full-house", scene: scene)
    }

    func testWaitingRoomFull() async throws {
        let timeline = try OfficeOverlapTests.timeline("full-house")
        let scene = WaitingRoomScene()
        scene.apply(timeline.snapshot(at: 49, now: Self.now).waitingRoom, removeAfterHours: 48, reduceMotion: true)
        try await Snapshot.assertScene("waiting-room-full", scene: scene)
    }
}
