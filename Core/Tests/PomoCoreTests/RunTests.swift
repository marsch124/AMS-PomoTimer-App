import XCTest
@testable import PomoCore

// The timer's rules, walked through with an invented clock.
final class RunTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private func at(_ s: TimeInterval) -> Date { t0.addingTimeInterval(s) }
    /// Preparation 1 min · Pomodoro 10 min · Pause 2 min · Pomodoro 10 min.
    private func template(auto: Bool? = nil) -> Template {
        Template(id: "t", name: "Test", autoAdvance: auto,
                 steps: [Step(id: "a", .prep, minutes: 1), Step(id: "b", .focus, minutes: 10), Step(id: "c", .pause, minutes: 2), Step(id: "d", .focus, minutes: 10)], now: t0)
    }

    func testCountsDownByTheClock() {
        var run = Run(template: template(), autoAdvance: true, now: t0)
        XCTAssertEqual(run.remaining(at(20)), 40)
        XCTAssertEqual(run.tick(at(59)), [])
        XCTAssertEqual(run.tick(at(60)), [.started(index: 1, at: at(60))])
        XCTAssertEqual(run.remaining(at(90)), 570)
        XCTAssertEqual(run.expectedEnd(at(90)), at(60 + 600 + 120 + 600))
    }

    func testASleepThroughSeveralPhasesIsCaughtUp() {
        var run = Run(template: template(), autoAdvance: true, now: t0)
        let events = run.tick(at(60 + 600 + 30))
        XCTAssertEqual(events, [.started(index: 1, at: at(60)), .started(index: 2, at: at(660))])
        XCTAssertEqual(run.index, 2)
        XCTAssertEqual(run.remaining(at(690)), 90)
        XCTAssertEqual(run.pomodoros, 1)
        XCTAssertEqual(run.focusSec, 600)
    }

    func testRunsToTheEnd() {
        var run = Run(template: template(), autoAdvance: true, now: t0)
        let events = run.tick(at(5000))
        XCTAssertEqual(events.last, .finished(at: at(60 + 600 + 120 + 600)))
        XCTAssertEqual(run.state, .finished)
        let s = run.end(at(5000))
        XCTAssertTrue(s.completed)
        XCTAssertEqual(s.pomodoros, 2); XCTAssertEqual(s.focusSec, 1200); XCTAssertEqual(s.phasesDone, 4); XCTAssertEqual(s.phasesTotal, 4)
        XCTAssertEqual(s.endedAt, at(1380))
    }

    func testWaitsForATapWhenToldTo() {
        var run = Run(template: template(auto: false), autoAdvance: true, now: t0)
        XCTAssertEqual(run.tick(at(200)), [.rangOut(index: 0, at: at(60))])
        XCTAssertEqual(run.state, .waiting)
        XCTAssertEqual(run.tick(at(900)), [], "nothing more happens until the tap")
        run.startNext(at(900))
        XCTAssertEqual(run.index, 1); XCTAssertEqual(run.remaining(at(900)), 600)
        XCTAssertEqual(run.comingEnds().count, 1, "only the phase on now is known")
    }

    func testMoreTimeReopensThePhaseAndCountsItOnce() {
        var run = Run(template: template(auto: false), autoAdvance: true, now: t0)
        _ = run.tick(at(60)); run.startNext(at(60))
        _ = run.tick(at(660))
        XCTAssertEqual(run.pomodoros, 1)
        run.extend(by: 60, at(700))
        XCTAssertEqual(run.state, .running); XCTAssertEqual(run.remaining(at(700)), 60)
        XCTAssertEqual(run.tick(at(760)), [.rangOut(index: 1, at: at(760))])
        XCTAssertEqual(run.pomodoros, 1, "not counted twice")
        XCTAssertEqual(run.focusSec, 660)
    }

    func testPauseStopsTheClock() {
        var run = Run(template: template(), autoAdvance: true, now: t0)
        run.pause(at(30))
        XCTAssertEqual(run.tick(at(500)), [])
        XCTAssertEqual(run.remaining(at(500)), 30)
        run.resume(at(500))
        XCTAssertEqual(run.tick(at(530)), [.started(index: 1, at: at(530))])
    }

    func testPlusAndMinusAMinute() {
        var run = Run(template: template(), autoAdvance: true, now: t0)
        run.adjust(by: 60, at(10))
        XCTAssertEqual(run.remaining(at(10)), 110)
        run.adjust(by: -600, at(10))
        XCTAssertEqual(run.remaining(at(10)), 1, "never below one second")
    }

    func testAPomodoroLeftAfterEightyPercentCounts() {
        var run = Run(template: template(), autoAdvance: true, now: t0)
        _ = run.tick(at(60))
        run.skip(at(60 + 480))          // 8 of 10 minutes
        XCTAssertEqual(run.pomodoros, 1); XCTAssertEqual(run.focusSec, 480); XCTAssertEqual(run.index, 2)
        run.skip(at(600))               // the pause, after one minute of two: not done
        run.skip(at(700))               // the second Pomodoro after 100 s: focus time, but no Pomodoro
        XCTAssertEqual(run.pomodoros, 1); XCTAssertEqual(run.focusSec, 580)
        XCTAssertEqual(run.state, .finished)
    }

    func testStoppingEarlyKeepsWhatWasDone() {
        var run = Run(template: template(), autoAdvance: true, now: t0)
        _ = run.tick(at(60 + 200))
        let s = run.end(at(260))
        XCTAssertFalse(s.completed); XCTAssertEqual(s.focusSec, 200); XCTAssertEqual(s.pomodoros, 0)
        XCTAssertTrue(Run.worthKeeping(s))
        var short = Run(template: template(), autoAdvance: true, now: t0)
        XCTAssertFalse(Run.worthKeeping(short.end(at(20))))
    }

    func testComingEndsAreTheNoticesToSet() {
        var run = Run(template: template(), autoAdvance: true, now: t0)
        XCTAssertEqual(run.comingEnds().map(\.at), [at(60), at(660), at(780), at(1380)])
        run.pause(at(30))
        XCTAssertTrue(run.comingEnds().isEmpty, "nothing rings while paused")
    }

    func testQuickTimerIsOnePomodoro() {
        var run = Run.quick(minutes: 25, now: t0)
        XCTAssertEqual(run.steps.count, 1); XCTAssertNil(run.templateID)
        XCTAssertEqual(run.tick(at(1500)), [.finished(at: at(1500))])
        XCTAssertEqual(run.pomodoros, 1)
    }

    func testARunSurvivesBeingStoredAndReadBack() throws {
        var run = Run(template: template(), autoAdvance: true, intention: "  Write  ", now: t0)
        _ = run.tick(at(100)); run.interrupted()
        let back = try JSONDecoder.app.decode(Run.self, from: JSONEncoder.app.encode(run))
        XCTAssertEqual(back.index, 1); XCTAssertEqual(back.intention, "Write"); XCTAssertEqual(back.interruptions, 1)
        XCTAssertEqual(back.remaining(at(100)), run.remaining(at(100)), accuracy: 0.01)
    }

    func testAnotherNumberOfPomodorosForOneRun() {
        let three = template().withPomodoros(3)
        XCTAssertEqual(three.steps.map(\.kind), ["prep", "focus", "pause", "focus", "pause", "focus"])
        XCTAssertEqual(three.steps.map(\.seconds), [60, 600, 120, 600, 120, 600])
        XCTAssertEqual(Set(three.steps.map(\.id)).count, 6)
        XCTAssertEqual(template().withPomodoros(1).steps.map(\.kind), ["prep", "focus"])
        XCTAssertEqual(Template.builtIns[1].withPomodoros(2).steps.map(\.kind), ["startup", "prep", "focus", "pause", "focus", "cooldown"])
    }

    func testPhaseNamesAreNumberedWhenTheyRepeat() {
        let run = Run(template: template(), autoAdvance: true, now: t0)
        XCTAssertEqual(run.title(of: 0), "Preparation"); XCTAssertEqual(run.title(of: 1), "Pomodoro 1"); XCTAssertEqual(run.title(of: 3), "Pomodoro 2")
    }
}

/// The second reviewer's findings of 0.1, each held by one small test.
final class RunReviewTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testAPomodoroCutDownDoesNotCount() {
        var run = Run.quick(minutes: 25, now: t0)
        for _ in 0..<24 { run.adjust(by: -60, t0.addingTimeInterval(10)) }
        _ = run.tick(t0.addingTimeInterval(70))
        XCTAssertEqual(run.state, .finished)
        XCTAssertEqual(run.pomodoros, 0, "one minute of a 25-minute Pomodoro is not a Pomodoro")
    }

    func testSkippingTheLastPhaseEarlyIsStoppedEarly() {
        var run = Run.quick(minutes: 25, now: t0)
        run.skip(t0.addingTimeInterval(10))
        let session = run.end(t0.addingTimeInterval(11))
        XCTAssertFalse(session.completed)
        XCTAssertFalse(Run.worthKeeping(session))
    }

    func testFocusIsSpreadOverTheHoursItRanThrough() {
        var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
        let start = c.date(from: DateComponents(year: 2026, month: 12, day: 1, hour: 8, minute: 30))!
        let s = Session(templateID: nil, name: "x", symbol: "hourglass", colour: 0, startedAt: start, endedAt: start.addingTimeInterval(3600),
                        focusSec: 3000, pomodoros: 2, phasesDone: 2, phasesTotal: 2, completed: true, intention: "", tags: [], interruptions: 0, now: start)
        let hours = Stats.byHour([s], calendar: c)
        XCTAssertEqual(hours[8], 1500); XCTAssertEqual(hours[9], 1500)
    }
}
