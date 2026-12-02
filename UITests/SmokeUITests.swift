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
        // Backstop for `click`: when another app's window covers the element at the moment of the
        // click, bring Kaisha forward. XCTest's own handlers otherwise spend 10 s a round on it and
        // then click whatever is on top (Firefox, on 2026-12-02), or press buttons in Kaisha's menu
        // bar window. XCTest calls monitors on the main thread, from inside the click.
        addUIInterruptionMonitor(withDescription: "Another app is in front of Kaisha") { _ in
            guard Thread.isMainThread else { return false }
            return MainActor.assumeIsolated {
                let app = XCUIApplication()  // the app under test, whichever launch it came from
                guard app.state != .runningForeground else { return false }
                app.activate()
                return true
            }
        }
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

    /// A click is a real mouse event at the element's position, so the element must be on top.
    /// The local check runs on Ian's Mac while he works, and macOS 14+ may refuse to activate an
    /// app launched in the background meanwhile: Kaisha's windows then sit behind his browser or
    /// Claude (both onboarding tests failed so on 2026-12-02). Bring Kaisha forward first, and
    /// again each round: he can click back into his own app at any moment.
    private func click(
        _ element: XCUIElement, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line
    ) {
        XCTAssertTrue(
            element.waitForExistence(timeout: 10), "\(element) should exist; \(onScreen(app))", file: file, line: line)
        for _ in 1...5 {
            app.activate()
            if waitUntilHittable(element, timeout: 2) { break }
            // Not hittable with Kaisha in front: it's below a scroll view's fold (Settings' Enable
            // button), and the click scrolls to it.
            if app.state == .runningForeground { break }
        }
        element.click()  // still covered: the interruption monitor brings Kaisha forward
    }

    /// Keys go to the frontmost app: bring Kaisha forward, or Return lands in Ian's browser and
    /// the test checks nothing.
    private func typeKey(_ key: XCUIKeyboardKey, in app: XCUIApplication) {
        app.activate()
        app.typeKey(key, modifierFlags: [])
    }

    nonisolated private var onboardingDone: URL { home.appending(path: "AppSupport/onboarding.json") }

    func testOnboardingRunsOnceAndRecordsCompletion() throws {
        // The always-on-top office panel can cover the welcome window's Next button; it did on a
        // 2026-11-30 local run, so the click landed on the panel.
        let app = launch(["KAISHA_PERF_PANEL": "hidden"])
        let welcome = app.windows["Welcome to Kaisha"]
        XCTAssertTrue(welcome.waitForExistence(timeout: 15), "onboarding should open on first run")
        XCTAssertTrue(welcome.staticTexts["What Kaisha reads"].waitForExistence(timeout: 5))
        click(welcome.buttons["Next"], in: app)
        XCTAssertTrue(welcome.buttons["Review Enhanced Mode…"].waitForExistence(timeout: 5), onScreen(app))
        click(welcome.buttons["Next"], in: app)
        XCTAssertTrue(welcome.staticTexts["A few preferences"].waitForExistence(timeout: 5))
        click(welcome.buttons["Open the Office"], in: app)
        XCTAssertTrue(welcome.waitForNonExistence(timeout: 5))
        XCTAssertTrue(FileManager.default.fileExists(atPath: onboardingDone.path))
        app.terminate()

        let again = launch()
        XCTAssertFalse(again.windows["Welcome to Kaisha"].waitForExistence(timeout: 4), "onboarding shows once")
        again.terminate()
    }

    private func markOnboardingDone() throws {
        try FileManager.default.createDirectory(
            at: home.appending(path: "AppSupport"), withIntermediateDirectories: true)
        try Data(#"{"version":1000,"completedAt":"2026-01-01T00:00:00Z"}"#.utf8).write(to: onboardingDone)
    }

    /// What the app shows, for failure messages: window titles and the first button labels.
    private func onScreen(_ app: XCUIApplication) -> String {
        let windows = app.windows.allElementsBoundByIndex.map(\.title)
        let buttons = app.buttons.allElementsBoundByIndex.prefix(25).map(\.label)
        return "windows: \(windows) · buttons: \(buttons)"
    }

    private func waitUntilHittable(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let hittable = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isHittable == true"), object: element)
        return XCTWaiter().wait(for: [hittable], timeout: timeout) == .completed
    }

    private func waitUntilEnabled(_ element: XCUIElement, timeout: TimeInterval = 10) -> Bool {
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "isEnabled == true"), object: element)
        return XCTWaiter().wait(for: [enabled], timeout: timeout) == .completed
    }

    /// Regression (2026-11-27): the Enhanced Mode tab had no tag and Settings opened through the
    /// dead `showSettingsWindow:` selector, so "Review Enhanced Mode…" did nothing and Enable was
    /// unreachable. Goes all the way to On; writes only to this test's temp KAISHA_CLAUDE_ROOT.
    func testOnboardingOpensEnhancedModeAndEnablesIt() throws {
        // The always-on-top office panel can cover the welcome window on the CI runner's screen.
        let app = launch(["KAISHA_PERF_PANEL": "hidden"])
        let welcome = app.windows["Welcome to Kaisha"]
        XCTAssertTrue(welcome.waitForExistence(timeout: 15))
        click(welcome.buttons["Next"], in: app)
        click(welcome.buttons["Review Enhanced Mode…"], in: app)
        let enable = app.buttons["Enable Enhanced Mode"]
        XCTAssertTrue(enable.waitForExistence(timeout: 10), "Settings should open on Enhanced Mode; \(onScreen(app))")
        XCTAssertTrue(waitUntilEnabled(enable), "Enable should be available once the change preview loads")
        // Stop before anything is written unless the pane targets this test's temp Claude root.
        // macOS static text carries its string in `value` (sometimes `label`), so match either.
        let folder = root.lastPathComponent
        let target = app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS %@ OR value CONTAINS %@", folder, folder))
        XCTAssertTrue(target.firstMatch.waitForExistence(timeout: 5), "Enhanced Mode must target the temp root")
        click(enable, in: app)
        XCTAssertTrue(app.buttons["Disable Enhanced Mode"].waitForExistence(timeout: 10), "Enhanced Mode should be on")
        let settings = try String(contentsOf: claude.appending(path: "settings.json"), encoding: .utf8)
        XCTAssertTrue(settings.contains("kaisha-bridge"), "hooks should be in the temp settings.json")
        app.terminate()
    }

    /// `kaisha://settings/enhanced` (PRD §12.3) opens Settings on the Enhanced Mode tab.
    func testSettingsURLOpensEnhancedMode() throws {
        try markOnboardingDone()
        let app = launch()
        app.open(URL(string: "kaisha://settings/enhanced")!)
        XCTAssertTrue(
            app.buttons["Enable Enhanced Mode"].waitForExistence(timeout: 10),
            "The link should open Enhanced Mode; \(onScreen(app))")
        app.terminate()
    }

    /// Security regression: a kaisha:// link brings the Enhanced Mode pane to the front, so Return
    /// must not turn it on. Changing settings.json takes a deliberate click (PRD §13.4).
    func testReturnDoesNotEnableEnhancedModeFromALink() throws {
        try markOnboardingDone()
        let app = launch()
        app.open(URL(string: "kaisha://settings/enhanced")!)
        let enable = app.buttons["Enable Enhanced Mode"]
        XCTAssertTrue(enable.waitForExistence(timeout: 10), "The link should open Enhanced Mode; \(onScreen(app))")
        XCTAssertTrue(waitUntilEnabled(enable))
        typeKey(.return, in: app)
        typeKey(.enter, in: app)
        XCTAssertFalse(app.buttons["Disable Enhanced Mode"].waitForExistence(timeout: 3), "Return must not enable it")
        XCTAssertFalse(FileManager.default.fileExists(atPath: claude.appending(path: "settings.json").path))
        app.terminate()
    }

    func testOfficeShowsSimulatedSessionsToVoiceOver() throws {
        try markOnboardingDone()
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
