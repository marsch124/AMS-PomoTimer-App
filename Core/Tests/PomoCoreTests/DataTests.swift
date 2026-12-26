import XCTest
@testable import PomoCore

// Nothing is lost when two copies of the file meet, the history figures, and bringing in the web app's backup.
// All values invented.
final class DataTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_790_000_000)
    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; c.firstWeekday = 2; return c }
    private func session(_ id: String, daysAgo: Int, hour: Int = 9, pomodoros: Int = 1, focusMin: Int = 25, tags: [String] = [], now: Date) -> Session {
        let day = cal.date(byAdding: .day, value: -daysAgo, to: cal.startOfDay(for: now))!
        let at = cal.date(bySettingHour: hour, minute: 0, second: 0, of: day)!
        return Session(id: id, name: "Test", startedAt: at, endedAt: at.addingTimeInterval(1800), focusSec: focusMin * 60, pomodoros: pomodoros, tags: tags, now: at)
    }

    // MARK: Merging

    func testTheNewestChangeWinsWhicheverCopyComesFirst() {
        var phone = Session(id: "s1", name: "A", startedAt: t0, endedAt: t0, focusSec: 60, pomodoros: 1, now: t0)
        let pad = phone
        phone.note = "Went well"; phone.meta.modifiedAt = t0.addingTimeInterval(60)
        let a = PomoData.merged(PomoData(sessions: [phone]), PomoData(sessions: [pad]))
        let b = PomoData.merged(PomoData(sessions: [pad]), PomoData(sessions: [phone]))
        XCTAssertEqual(a, b)
        XCTAssertEqual(a.sessions[0].note, "Went well")
    }

    func testARemovedBuiltInTemplateStaysRemovedOnADeviceThatStillHasIt() {
        var mine = PomoData().withBuiltIns()
        let i = mine.templates.firstIndex { $0.id == "builtin_burst" }!
        mine.templates[i].meta.deletedAt = t0; mine.templates[i].meta.modifiedAt = t0
        let fresh = PomoData().withBuiltIns()
        let merged = PomoData.merged(fresh, mine).withBuiltIns()
        XCTAssertEqual(merged.templates.count, 5)
        XCTAssertNil(merged.template("builtin_burst"))
        XCTAssertEqual(merged.liveTemplates.count, 4)
    }

    func testAFreshDeviceHoldsNothingAndAChangeMakesItHoldSomething() {
        var d = PomoData().withBuiltIns()
        XCTAssertTrue(d.holdsNothing, "only untouched built-ins: never written over a real file")
        d.templates[0].name = "Mine"; d.templates[0].meta.modifiedAt = t0
        XCTAssertFalse(d.holdsNothing)
        XCTAssertFalse(PomoData(prefs: [Prefs(now: t0)]).holdsNothing)
    }

    func testRestoringBuiltInsBringsBackARemovedOne() {
        var d = PomoData().withBuiltIns()
        d.templates[1].meta.deletedAt = t0; d.templates[1].meta.modifiedAt = t0
        d.templates[0].steps.removeLast(); d.templates[0].meta.modifiedAt = t0
        let back = d.restoringBuiltIns(now: t0.addingTimeInterval(5))
        XCTAssertEqual(back.liveTemplates.count, 5)
        XCTAssertEqual(back.template("builtin_classic")?.steps.count, 6)
    }

    func testAnUnreadableRecordIsKeptAsItIs() throws {
        let text = """
        {"format":1,"templates":[],"prefs":[],"sessions":[{"id":"ok","name":"A","startedAt":"2027-03-01T09:00:00.000Z","focusSec":60},
        {"id":"odd","name":"B","startedAt":20270301,"focusSec":"a lot"}]}
        """
        let d = try JSONDecoder.app.decode(PomoData.self, from: Data(text.utf8))
        XCTAssertEqual(d.sessions.count, 1)
        XCTAssertEqual(d.unreadableSessions.count, 1)
        let again = try JSONDecoder.app.decode(PomoData.self, from: JSONEncoder.app.encode(d))
        XCTAssertEqual(again.unreadableSessions, d.unreadableSessions, "written back untouched")
    }

    func testAFileOfANewerVersionIsKnown() throws {
        let d = try JSONDecoder.app.decode(PomoData.self, from: Data(#"{"format":9,"somethingNew":[1,2]}"#.utf8))
        XCTAssertTrue(d.isFromNewerVersion)
    }

    func testPuttingBackACopyHoldsOnEveryDevice() {
        let now = Date(timeIntervalSince1970: 1_798_000_000)
        let copy = PomoData.sample(now: now, calendar: cal)
        var current = copy
        current.sessions.append(session("later", daysAgo: 0, hour: 1, now: now))
        current.sessions[0].note = "changed since"; current.sessions[0].meta.modifiedAt = now
        let r = DataGuard.restored(copy: copy, current: current, now: now.addingTimeInterval(60))
        XCTAssertEqual(r.removed, 1)
        let merged = PomoData.merged(current, r.data)
        XCTAssertNil(merged.session("later"))
        XCTAssertEqual(merged.sessions.first { $0.id == copy.sessions[0].id }?.note, copy.sessions[0].note)
        XCTAssertTrue(merged.templates.filter(\.isBuiltIn).allSatisfy(\.isUntouched))
        XCTAssertTrue(DataGuard.bytesHold(try! JSONEncoder.app.encode(merged), merged))
    }

    // MARK: Figures

    func testTodayAndTheRowOfDays() {
        let now = cal.date(from: DateComponents(year: 2027, month: 3, day: 18, hour: 12))!
        var list = [session("a", daysAgo: 1, now: now), session("b", daysAgo: 2, pomodoros: 2, focusMin: 50, now: now), session("c", daysAgo: 3, now: now),
                    session("d", daysAgo: 6, now: now), session("e", daysAgo: 7, now: now), session("f", daysAgo: 8, now: now), session("g", daysAgo: 9, now: now)]
        XCTAssertEqual(Stats.today(list, now: now, calendar: cal), Stats.Sum())
        var s = Stats.streak(list, now: now, calendar: cal)
        XCTAssertEqual(s.current, 3, "today is still empty: the row up to yesterday counts")
        XCTAssertEqual(s.longest, 4)
        list.append(session("h", daysAgo: 0, pomodoros: 2, focusMin: 50, now: now))
        s = Stats.streak(list, now: now, calendar: cal)
        XCTAssertEqual(s.current, 4)
        XCTAssertEqual(Stats.today(list, now: now, calendar: cal), Stats.Sum(pomodoros: 2, focusSec: 3000, sessions: 1))
        let bars = Stats.lastDays(list, days: 28, now: now, calendar: cal)
        XCTAssertEqual(bars.count, 28); XCTAssertEqual(bars.last?.pomodoros, 2); XCTAssertEqual(bars[27 - 2].focusSec, 3000)
        XCTAssertEqual(Stats.byHour(list, calendar: cal)[9], (7 * 25 + 2 * 50 - 25) * 60)
    }

    func testASessionWithoutAPomodoroDoesNotCountForTheRow() {
        let now = cal.date(from: DateComponents(year: 2027, month: 3, day: 18, hour: 12))!
        let s = Stats.streak([session("a", daysAgo: 0, pomodoros: 0, focusMin: 5, now: now)], now: now, calendar: cal)
        XCTAssertEqual(s.current, 0)
    }

    func testFocusPerTagThisWeek() {
        let now = cal.date(from: DateComponents(year: 2027, month: 3, day: 18, hour: 12))!      // a Thursday
        let list = [session("a", daysAgo: 0, focusMin: 25, tags: ["writing"], now: now), session("b", daysAgo: 2, focusMin: 50, tags: ["Writing", "admin"], now: now),
                    session("c", daysAgo: 5, focusMin: 25, tags: ["writing"], now: now)]
        let tags = Stats.tagsThisWeek(list, now: now, calendar: cal)
        XCTAssertEqual(tags.map(\.tag), ["writing", "admin"])
        XCTAssertEqual(tags.first?.focusSec, 75 * 60, "last week's session is not in")
    }

    func testSpans() {
        XCTAssertEqual(Span.text(45), "45 s"); XCTAssertEqual(Span.text(1500), "25 min"); XCTAssertEqual(Span.text(3900), "1 h 05")
        XCTAssertEqual(Span.clock(1122), "18:42"); XCTAssertEqual(Span.clock(3900), "1:05:00"); XCTAssertEqual(Span.clock(0.4), "0:01")
    }

    func testTagsAreCleaned() {
        XCTAssertEqual(Tags.clean([" Work ", "work", "Deep   focus", "", "a", "b", "c", "d", "e"]), ["work", "deep focus", "a", "b", "c", "d"])
    }

    // MARK: The web app's backup

    private let backup = """
    {"app":"AMS PomoTimer","version":2,"exportedAt":"2026-10-01T08:00:00.000Z",
     "templates":[
      {"id":"t-built","builtin":true,"name":"Classic Pomodoro","icon":"tomato","color":"#FF2E63","autoAdvance":null,"steps":[{"id":"x","type":"focus","label":"Pomodoro","seconds":1500}]},
      {"id":"t-own","builtin":false,"name":"Evening hour","icon":"moon","color":"#B44CFF","autoAdvance":false,"createdAt":1790000000000,"updatedAt":1790000500000,
       "steps":[{"id":"a","type":"prep","label":"Preparation","seconds":120},{"id":"b","type":"focus","label":"Reading","seconds":2400},{"id":"c","type":"siesta","label":"?","seconds":60}]}],
     "history":[
      {"id":"h1","templateId":"t-own","name":"Evening hour","icon":"moon","color":"#B44CFF","startedAt":1790001000000,"endedAt":1790003700000,"focusSec":2400,"pomodoros":1,
       "phasesDone":2,"phasesTotal":2,"completed":true,"intention":"A chapter","tags":["Reading"],"interruptions":1,"note":"Good"},
      {"id":"h2","name":"5 min Pomodoro","icon":"tomato","color":"#FF2E63","startedAt":1790010000000,"endedAt":1790010300000,"focusSec":300,"pomodoros":1}],
     "settings":{"dailyGoal":3,"lang":"en"}}
    """

    func testAWebBackupComesAcross() throws {
        let found = try XCTUnwrap(WebImport.read(Data(backup.utf8)))
        XCTAssertEqual(found.templates.count, 1, "built-in ones are already here")
        let t = found.templates[0]
        XCTAssertEqual(t.id, "web_t-own"); XCTAssertEqual(t.symbol, "star.fill"); XCTAssertEqual(t.colour, 1); XCTAssertEqual(t.autoAdvance, false)
        XCTAssertEqual(t.steps.map(\.title), ["Preparation", "Reading"], "a phase kind this app does not know is left out")
        XCTAssertEqual(t.steps[0].label, "", "the kind's own name is not kept as his name")
        XCTAssertEqual(found.sessions.count, 2)
        XCTAssertEqual(found.sessions[0].tags, ["reading"]); XCTAssertEqual(found.sessions[0].note, "Good"); XCTAssertEqual(found.sessions[0].interruptions, 1)
        XCTAssertEqual(found.sessions[1].colour, 2, "the web app's red-pink becomes plum")
        XCTAssertEqual(found.dailyGoal, 3)
    }

    func testBringingTheSameBackupInTwiceAddsNothing() throws {
        let found = try XCTUnwrap(WebImport.read(Data(backup.utf8)))
        let first = PomoData().withBuiltIns().bringingIn(found)
        XCTAssertEqual(first.added, WebImport.Added(templates: 1, sessions: 2, goal: true))
        XCTAssertEqual(first.data.settings.dailyGoal, 3)
        var d = first.data
        let i = d.sessions.firstIndex { $0.id == "web_h2" }!
        d.sessions[i].meta.deletedAt = t0; d.sessions[i].meta.modifiedAt = t0
        let second = d.bringingIn(found)
        XCTAssertTrue(second.added.nothing, "also what was removed here stays removed")
        XCTAssertEqual(second.data, d)
    }

    func testSomethingElseIsNotABackup() {
        XCTAssertNil(WebImport.read(Data(#"{"app":"Something else","history":[]}"#.utf8)))
        XCTAssertNil(WebImport.read(Data("not json".utf8)))
    }

    func testTheSampleIsWhole() {
        let now = Date(timeIntervalSince1970: 1_798_000_000)
        let d = PomoData.sample(now: now, calendar: cal)
        XCTAssertEqual(d.liveTemplates.count, 6); XCTAssertGreaterThan(d.liveSessions.count, 8)
        XCTAssertEqual(d.template(named: " classic pomodoro ")?.id, "builtin_classic")
        XCTAssertEqual(d.liveTemplates.first?.pomodoros, 2); XCTAssertEqual(d.liveTemplates.first?.totalSeconds, 65 * 60)
    }
}
