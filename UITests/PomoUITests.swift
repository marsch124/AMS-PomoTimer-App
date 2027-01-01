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

    private func picture(_ app: XCUIApplication, _ name: String) {
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "03-" + name; shot.lifetime = .keepAlways
        add(shot)
    }

    /// The main path, for real: start a quick timer, see it count, pause, stop.
    func testAQuickTimerRunsAndStops() {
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
        // A few seconds are nothing to keep: only "discard" is offered.
        XCTAssertTrue(app.buttons["Stop and discard"].firstMatch.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Stop and keep in History"].exists)
        app.buttons["Stop and discard"].firstMatch.tap()
        XCTAssertTrue(el(app, "home-goal").waitForExistence(timeout: 5), "the start screen is back")
    }

    /// Eleven minutes into a session for a task: the timer names task and project, and keeping it opens the note page.
    func testASessionForATaskIsKept() {
        let app = launch(["-run", "running", "-job", "yes"])
        XCTAssertTrue(el(app, "timer-intention").waitForExistence(timeout: 20))
        XCTAssertTrue(el(app, "timer-intention").label.contains("Plan the Kungsleden trip"), el(app, "timer-intention").label)
        picture(app, "timer")
        el(app, "timer-stop").tap()
        XCTAssertTrue(app.buttons["Stop and keep in History"].firstMatch.waitForExistence(timeout: 5))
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

    #if os(iOS)
    /// Start links. `app.open` starts the app anew with the link, so each step is a link at a cold start.
    func testStartLinksAlwaysAnswer() {
        let task = URL(string: "amspomotimer://quick?min=25&task=Book%20the%20night%20train&project=p-0123456789ab&title=Plan%20the%20Kungsleden%20trip")!
        func opened(_ url: URL, _ extra: [String]) -> XCUIApplication {
            let app = XCUIApplication()
            app.launchArguments = ["-demo"] + extra
            app.open(url)
            return app
        }
        // A page with Save is open: it says so, and the session starts when it closes.
        var app = opened(task, ["-sheet", "newtemplate"])
        let ok = app.alerts.buttons["OK"].firstMatch
        XCTAssertTrue(ok.waitForExistence(timeout: 20), "the open page says that a link waits")
        picture(app, "waits")
        ok.tap()
        el(app, "template-cancel").tap()
        XCTAssertTrue(el(app, "timer-intention").waitForExistence(timeout: 10), "the link starts when the page closes")
        XCTAssertTrue(el(app, "timer-intention").label.contains("Book the night train"))

        // A session is on: a line says why nothing started.
        app = opened(task, ["-run", "running"])
        XCTAssertTrue(el(app, "timer-notice").waitForExistence(timeout: 20))
        XCTAssertTrue(el(app, "timer-notice").label.contains("still running"), el(app, "timer-notice").label)
        picture(app, "busy")

        // The last one ended hours ago without Done: it is kept, the new one starts, and a line says both.
        app = opened(task, ["-run", "left"])
        XCTAssertTrue(el(app, "timer-intention").waitForExistence(timeout: 20))
        XCTAssertTrue(el(app, "timer-intention").label.contains("Book the night train"), el(app, "timer-intention").label)
        XCTAssertTrue(el(app, "timer-notice").label.contains("kept in History"), el(app, "timer-notice").label)
        picture(app, "kept")
    }
    #endif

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

extension PomoUITests {
    /// A tag is found by typing in the list, ticked, and then stands on the page.
    func testFindingATag() {
        let app = XCUIApplication(); app.launchArguments = ["-demo", "-sheet", "start"]; app.launch()
        let q = { (id: String) in app.descendants(matching: .any)[id].firstMatch }
        XCTAssertTrue(q("start-go").waitForExistence(timeout: 30))
        for _ in 0..<6 where !(q("tag-pick").exists && q("tag-pick").isHittable) { app.swipeUp(velocity: .slow) }
        q("tag-pick").tap()
        let search = q("tag-pick-search")
        XCTAssertTrue(search.waitForExistence(timeout: 10)); search.typeText("stud")
        XCTAssertFalse(q("tag-pick-row-admin").exists)
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "tag-list"; shot.lifetime = .keepAlways; add(shot)
        q("tag-pick-row-study").tap()
        q("tag-pick-cancel").tap()
        XCTAssertTrue(q("tag-study").waitForExistence(timeout: 10))
        // Up to six: then the page says why no more can be added.
        q("tag-pick").tap()
        XCTAssertTrue(search.waitForExistence(timeout: 10))
        for tag in ["work", "admin", "writing", "reading", "planning", "creative", "health"] where !q("tag-full").exists {
            let row = q("tag-pick-row-\(tag)")
            if !row.isSelected { row.tap() }
        }
        q("tag-pick-cancel").tap()
        XCTAssertTrue(q("tag-full").waitForExistence(timeout: 10))
    }
}
