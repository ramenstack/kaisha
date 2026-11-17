import XCTest

/// XCUITest smoke suite (Phase 1.1): first-run onboarding, the office with simulated sessions,
/// and VoiceOver labels. Every launch is isolated: a fresh temp KAISHA_HOME and an empty
/// KAISHA_CLAUDE_ROOT, so the real ~/.claude and ~/.kaisha are never touched.
@MainActor
final class SmokeUITests: XCTestCase {
    nonisolated private let root = FileManager.default.temporaryDirectory.appending(
        path: "kaisha-ui-\(UUID().uuidString)")
    nonisolated private var home: URL { root.appending(path: "h") }
    nonisolated private var claude: URL { root.appending(path: "c") }

    override func setUpWithError() throws {
        continueAfterFailure = false
        try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: claude.appending(path: "sessions"), withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: root)
    }

    private func launch(_ extra: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchEnvironment = ["KAISHA_HOME": home.path, "KAISHA_CLAUDE_ROOT": claude.path].merging(extra) { $1 }
        app.launch()
        return app
    }

    nonisolated private var onboardingDone: URL { home.appending(path: "AppSupport/onboarding.json") }

    func testOnboardingRunsOnceAndRecordsCompletion() throws {
        let app = launch()
        let welcome = app.windows["Welcome to Kaisha"]
        XCTAssertTrue(welcome.waitForExistence(timeout: 15), "onboarding should open on first run")
        XCTAssertTrue(welcome.staticTexts["What Kaisha reads"].waitForExistence(timeout: 5))
        welcome.buttons["Next"].click()
        XCTAssertTrue(welcome.buttons["Review Enhanced Mode…"].waitForExistence(timeout: 5))
        welcome.buttons["Next"].click()
        XCTAssertTrue(welcome.staticTexts["A few preferences"].waitForExistence(timeout: 5))
        welcome.buttons["Open the Office"].click()
        XCTAssertTrue(welcome.waitForNonExistence(timeout: 5))
        XCTAssertTrue(FileManager.default.fileExists(atPath: onboardingDone.path))
        app.terminate()

        let again = launch()
        XCTAssertFalse(again.windows["Welcome to Kaisha"].waitForExistence(timeout: 4), "onboarding shows once")
        again.terminate()
    }

    func testOfficeShowsSimulatedSessionsToVoiceOver() throws {
        try FileManager.default.createDirectory(
            at: home.appending(path: "AppSupport"), withIntermediateDirectories: true)
        try Data(#"{"version":1000,"completedAt":"2026-01-01T00:00:00Z"}"#.utf8).write(to: onboardingDone)
        let timeline = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Simulator/all-states.json")
        let app = launch(["KAISHA_SIMULATOR_TIMELINE": timeline.path, "KAISHA_DEBUG_REDUCE_MOTION": "1"])
        // Each seated salaryman is an accessible button labelled "<name>, <activity>, <elapsed>".
        let payments = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Payments API, '")).firstMatch
        XCTAssertTrue(payments.waitForExistence(timeout: 15), "the office should list simulated sessions")
        XCTAssertGreaterThanOrEqual(
            app.buttons.matching(NSPredicate(format: "label MATCHES '.+, .+, .+'")).count, 6)
        app.terminate()
    }
}
