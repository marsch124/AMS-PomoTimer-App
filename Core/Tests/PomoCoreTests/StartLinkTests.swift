import XCTest
@testable import PomoCore

// Start links and the line for PARAGON. Everything here is invented.
final class StartLinkTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    private func link(_ s: String) throws -> StartLink { try XCTUnwrap(StartLink(try XCTUnwrap(URL(string: s)))) }
    private func template(_ id: String, _ name: String, _ steps: [Step]) -> Template { Template(id: id, name: name, steps: steps, now: t0) }

    func testALinkCarriesTheTask() throws {
        let l = try link("amspomotimer://start?template=Deep%20Work&task=Book%20the%20night%0Atrain%20%26%20ferry&taskID=t1a2b3c&project=p-0123456789ab&title=Plan%20the%20trip")
        XCTAssertEqual(l.what, .template("Deep Work"))
        XCTAssertEqual(l.job, Job(project: "p-0123456789ab", projectTitle: "Plan the trip", task: "Book the night train & ferry", taskID: "t1a2b3c"))
        XCTAssertNil(try link("amspomotimer://start?template=A&project=p-1&title=X").job, "not PARAGON's mark")
        XCTAssertEqual(try link("amspomotimer://quick?min=9999").what, .quick(minutes: 360))
        XCTAssertEqual(try link("amspomotimer://timer?task=A"), StartLink(what: .show))
        XCTAssertNil(StartLink(URL(string: "https://example.com/start")!))
    }

    func testEveryLinkGetsAnAnswer() throws {
        let rest = template("r", "Rest", [Step(.pause, minutes: 5)]), work = template("w", "Work", [Step(.focus, minutes: 25)]), empty = template("e", "Empty", [])
        let all = [empty, rest, work]
        func answer(_ s: String, last: String? = nil, _ t: [Template]? = nil) throws -> StartLink.Answer { try link(s).answer(templates: t ?? all, last: last) }
        XCTAssertEqual(try answer("amspomotimer://start?template=wORK"), .start(work))
        XCTAssertEqual(try answer("amspomotimer://last", last: "r"), .start(rest))
        XCTAssertEqual(try answer("amspomotimer://start?task=A", last: "r"), .start(work), "a task needs a Pomodoro")
        XCTAssertEqual(try answer("amspomotimer://last", []), .quick(minutes: 25))
        for s in ["start?template=Gone", "start?template=Empty", "start?template=Rest&task=A", "dance", "/start?task=A", "quick?min=abc"] {
            guard case .no(let why) = try answer("amspomotimer://" + s) else { return XCTFail(s) }
            XCTAssertFalse(why.isEmpty)
        }
    }

    func testAFinishedSessionKeepsItselfAfterTenMinutes() {
        var run = Run(template: template("w", "Work", [Step(.focus, minutes: 25)]), autoAdvance: true, now: t0)
        XCTAssertFalse(run.keepsItself(t0.addingTimeInterval(9000)), "not finished: never")
        _ = run.tick(t0.addingTimeInterval(1500))
        XCTAssertFalse(run.keepsItself(t0.addingTimeInterval(1500 + 599)))
        XCTAssertTrue(run.keepsItself(t0.addingTimeInterval(1500 + 600)))
        var again = run
        XCTAssertEqual(run.end(t0.addingTimeInterval(3000)).id, again.end(t0.addingTimeInterval(4000)).id, "kept twice is one session")
    }

    /// A run saved by 0.1.1 has no task and still reads.
    func testAnOldSavedRunStillReads() throws {
        var run = Run(template: template("w", "Work", [Step(.focus, minutes: 25)]), autoAdvance: true, now: t0)
        run.job = Job(task: "A")
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: JSONEncoder.app.encode(run)) as? [String: Any])
        XCTAssertNotNil(object.removeValue(forKey: "job"))
        let old = try JSONDecoder.app.decode(Run.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(old.job); XCTAssertEqual(old.id, run.id); XCTAssertEqual(old.state, .running)
    }

    func testOneLinePerSessionForPARAGON() throws {
        func session(_ id: String, _ focus: Int, _ end: Date) -> Session { Session(id: id, name: "Work", startedAt: end.addingTimeInterval(-1800), endedAt: end, focusSec: focus, pomodoros: 1, now: end) }
        let job = Job(project: "p-0123456789ab", task: "Book the train", taskID: "t1a2b")
        XCTAssertNil(WorkLine(session("s0", 59, t0), job: job, device: "iPhone"), "under a minute")
        XCTAssertNil(WorkLine(session("s0", 600, t0), job: nil, device: "iPhone"), "no task")
        let first = try XCTUnwrap(WorkLine(session("s1", 1500, t0), job: job, device: "iPhone"))
        XCTAssertEqual(first.focusMinutes, 25); XCTAssertEqual(first.end, "2027-01-15T08:00:00Z")
        let strange = Data("{\"from\":\"a newer version\"}\n".utf8)
        let one = try XCTUnwrap(WorkReport.adding([first, first], to: strange, now: t0))
        XCTAssertEqual(one.split(separator: 0x0A).count, 2)
        XCTAssertNil(WorkReport.adding([first], to: one, now: t0), "already there")
        let late = t0.addingTimeInterval(61 * 86_400)
        let second = try XCTUnwrap(WorkLine(session("s2", 90, late), job: job, device: "Mac"))
        let two = try XCTUnwrap(WorkReport.adding([second], to: one, now: late))
        let text = String(decoding: two, as: UTF8.self)
        XCTAssertTrue(text.hasPrefix(String(decoding: strange, as: UTF8.self)), "what cannot be read stays")
        XCTAssertFalse(text.contains("\"s1\"")); XCTAssertTrue(text.contains("\"s2\""))
    }

    func testTheAbilityFileIsWrittenOnce() throws {
        let data = try XCTUnwrap(AppAbilities.data(build: 4, existing: nil))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "{\"build\":4,\"can\":[\"taskStart\",\"report\"]}")
        XCTAssertNil(AppAbilities.data(build: 4, existing: data))
        XCTAssertNotNil(AppAbilities.data(build: 5, existing: data))
    }
}
