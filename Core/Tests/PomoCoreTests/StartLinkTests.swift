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
        XCTAssertNotNil(object.removeValue(forKey: "stretches"))
        let old = try JSONDecoder.app.decode(Run.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertNil(old.job); XCTAssertNil(old.stretches, "not a half list"); XCTAssertEqual(old.id, run.id); XCTAssertEqual(old.state, .running)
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

    /// Pauses, breaks and a phase left waiting are not in the stretches; together they are the focus time.
    func testTheRealStretchesOfFocusAreSent() throws {
        func at(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }
        var run = Run(template: template("w", "Work", [Step(.focus, minutes: 25), Step(.pause, minutes: 5), Step(.focus, minutes: 25)]), autoAdvance: false, now: t0)
        run.job = Job(task: "A")
        run.pause(at(10)); run.resume(at(20))
        _ = run.tick(at(100))                  // rang out at 35, left waiting
        run.startNext(at(100)); run.skip(at(102))
        run.extend(by: 60, at(103))            // not waiting: nothing
        run.adjust(by: 60, at(103))
        let session = run.end(at(112))
        XCTAssertEqual(run.stretches, [.init(start: t0, end: at(10)), .init(start: at(20), end: at(35)), .init(start: at(102), end: at(112))])
        XCTAssertEqual(session.focusSec, 35 * 60)
        let line = try XCTUnwrap(WorkLine(session, job: run.job, stretches: run.stretches, device: "Mac"))
        XCTAssertEqual(line.runs?.count, 3)
        XCTAssertEqual(line.runs?.first, .init(start: "2027-01-15T08:00:00Z", end: "2027-01-15T08:10:00Z"))
        XCTAssertNil(WorkLine(session, job: run.job, stretches: [.init(start: t0, end: at(3))], device: "Mac")?.runs, "they do not add up")
        // Ten seconds of pause, and many short stretches: not a minute is lost, and none stands twice.
        func seconds(_ s: Double) -> Date { t0.addingTimeInterval(s) }
        let short: [Run.Stretch] = [.init(start: seconds(5), end: seconds(100)), .init(start: seconds(110), end: seconds(230)), .init(start: seconds(240), end: seconds(269))]
        let small = Session(id: "s9", name: "Work", startedAt: t0, endedAt: seconds(269), focusSec: 244, pomodoros: 1, now: t0)
        XCTAssertEqual(WorkLine(small, job: run.job, stretches: short, device: "Mac")?.runs,
                       [.init(start: "2027-01-15T08:00:00Z", end: "2027-01-15T08:02:00Z"), .init(start: "2027-01-15T08:02:00Z", end: "2027-01-15T08:04:00Z")])
        XCTAssertNil(WorkLine(small, job: run.job, stretches: short.reversed(), device: "Mac")?.runs, "the clock was set back")
        XCTAssertNil(WorkLine(session, job: run.job, device: "Mac")?.runs)
    }

    /// Whatever he taps: the stretches add up to the focus time, in order, never over each other.
    func testStretchesAlwaysAddUp() {
        var seed: UInt64 = 7
        func roll(_ n: UInt64) -> UInt64 { seed = seed &* 6364136223846793005 &+ 1442695040888963407; return (seed >> 33) % n }
        for _ in 0..<500 {
            var now = t0
            var run = Run(template: template("w", "Work", [Step(.focus, minutes: 10), Step(.pause, minutes: 3), Step(.focus, minutes: 10)]), autoAdvance: roll(2) == 0, now: now)
            for _ in 0..<25 {
                now += Double(roll(240)); _ = run.tick(now)
                switch roll(8) {
                case 0: run.pause(now)
                case 1: run.resume(now)
                case 2: run.adjust(by: roll(2) == 0 ? 60 : -60, now)
                case 3: run.startNext(now)
                case 4: run.extend(by: 60, now)
                case 5: run.skip(now)
                case 6: run.back(now)
                default: break
                }
            }
            let session = run.end(now)
            let all = run.stretches ?? []
            XCTAssertEqual(all.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }, run.focusSec, accuracy: 0.01)
            XCTAssertTrue(zip(all, all.dropFirst()).allSatisfy { $0.end <= $1.start })
            XCTAssertTrue(all.allSatisfy { $0.start >= run.startedAt && $0.end <= run.finishedAt! })
            guard let line = WorkLine(session, job: Job(task: "A"), stretches: all, device: "Mac") else { continue }
            let pieces = (line.runs ?? []).map { (try! Date($0.start, strategy: .iso8601), try! Date($0.end, strategy: .iso8601)) }
            XCTAssertEqual(pieces.reduce(0) { $0 + $1.1.timeIntervalSince($1.0) }, Double(line.focusMinutes) * 60)
            XCTAssertTrue(zip(pieces, pieces.dropFirst()).allSatisfy { $0.1 <= $1.0 })
        }
    }

    func testSkippedThenAMinuteMoreCountsOnlyWhatRan() {
        var run = Run(template: template("w", "Work", [Step(.focus, minutes: 25)]), autoAdvance: true, now: t0)
        run.skip(t0.addingTimeInterval(120)); run.extend(by: 60, t0.addingTimeInterval(130))
        _ = run.tick(t0.addingTimeInterval(400))
        let session = run.end(t0.addingTimeInterval(400))
        XCTAssertEqual(session.focusSec, 180); XCTAssertEqual(session.pomodoros, 0)
        XCTAssertFalse(session.completed, "three of 25 minutes: ended early")
    }

    func testTheAbilityFileIsWrittenOnce() throws {
        let data = try XCTUnwrap(AppAbilities.data(build: 4, existing: nil))
        XCTAssertEqual(String(decoding: data, as: UTF8.self), "{\"build\":4,\"can\":[\"taskStart\",\"report\"]}")
        XCTAssertNil(AppAbilities.data(build: 4, existing: data))
        XCTAssertNotNil(AppAbilities.data(build: 5, existing: data))
    }
}
