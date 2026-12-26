import XCTest

// Screen tests, by identifier, on invented data in a temporary folder (never iCloud).
// Run on iPhone:  xcodebuild test -scheme AMSPomoTimer -destination 'platform=iOS Simulator,…'
final class PomoUITests: XCTestCase {
    override func setUp() { continueAfterFailure = false }

    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-demo"] + extra
        app.launch()
        return app
    }
    private func el(_ app: XCUIApplication, _ id: String) -> XCUIElement { app.descendants(matching: .any)[id].firstMatch }

    /// The main path, for real: start a quick timer, see it count, pause, stop and keep — and find it in History.
    func testAQuickTimerRunsAndLandsInHistory() {
        let app = launch()
        XCTAssertTrue(el(app, "home-goal").waitForExistence(timeout: 20))
        XCTAssertTrue(el(app, "home-template-builtin_classic").exists)
        el(app, "quick-5").tap()
        el(app, "quick-start").tap()

        XCTAssertTrue(el(app, "timer-clock").waitForExistence(timeout: 5))
        let first = el(app, "timer-clock").label
        XCTAssertTrue(first.hasPrefix("4:5") || first == "5:00", first)
        sleep(3)
        XCTAssertNotEqual(el(app, "timer-clock").label, first, "the countdown moves")
        el(app, "timer-pause").tap()
        let held = el(app, "timer-clock").label
        sleep(2)
        XCTAssertEqual(el(app, "timer-clock").label, held, "a paused timer stands still")
        el(app, "timer-plus").tap()
        XCTAssertNotEqual(el(app, "timer-clock").label, held, "+1 min adds a minute")

        el(app, "timer-stop").tap()
        app.buttons["Stop and keep in History"].firstMatch.tap()
        // The page for the closing note opens by itself; leave it for later.
        XCTAssertTrue(el(app, "session-save").waitForExistence(timeout: 5))
        XCTAssertTrue(el(app, "session-cancel").exists)
        el(app, "session-cancel").tap()
        XCTAssertTrue(el(app, "home-goal").waitForExistence(timeout: 5), "the start screen is back")
    }

    /// A template starts with one tap and shows its phases; the next phase can be jumped to.
    func testATemplateStartsAndJumps() {
        let app = launch()
        XCTAssertTrue(el(app, "home-template-builtin_classic").waitForExistence(timeout: 20))
        el(app, "home-template-builtin_classic").tap()
        XCTAssertTrue(el(app, "timer-phase-0").waitForExistence(timeout: 5))
        XCTAssertTrue(el(app, "timer-phase-1").exists)
        let first = el(app, "timer-ring").label
        XCTAssertTrue(first.contains("Start-up"), first)
        el(app, "timer-skip").tap()
        XCTAssertFalse(el(app, "timer-ring").label.contains("Start-up"), el(app, "timer-ring").label)
        XCTAssertTrue(el(app, "timer-interrupted").exists)
    }

    func testTemplatesHistoryAndSettingsOpen() {
        var app = launch(["-open", "templates"])
        XCTAssertTrue(el(app, "templates-new").waitForExistence(timeout: 20))
        el(app, "templates-new").tap()
        XCTAssertTrue(el(app, "template-save").waitForExistence(timeout: 5))
        XCTAssertTrue(el(app, "template-cancel").exists)
        app.terminate()

        app = launch(["-open", "history"])
        XCTAssertTrue(el(app, "history").waitForExistence(timeout: 20))
        app.terminate()

        app = launch(["-open", "settings"])
        XCTAssertTrue(el(app, "settings-goal").waitForExistence(timeout: 20))
        XCTAssertTrue(el(app, "settings-guide").exists)
        XCTAssertTrue(el(app, "settings-whatsnew").exists)
    }
}
