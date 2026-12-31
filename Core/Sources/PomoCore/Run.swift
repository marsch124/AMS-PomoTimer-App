import Foundation

// A session while it runs. Pure rules, no clock of its own: every call is handed "now", so the countdown is
// right after the device slept, and a test can walk through an hour in a millisecond.
//
// The rules (taken over from the web app):
//  · Only time really spent in a Pomodoro phase counts as focus time.
//  · A phase counts as done when it rang out, or when it was left after at least 80 % of its length;
//    a Pomodoro phase that counts as done is one Pomodoro.
//  · "More time" after a phase rang out reopens that phase; it is never counted twice.

public struct Run: Codable, Equatable, Sendable {
    public enum State: String, Sendable { case running, paused, waiting, finished }

    public var id: String
    public var templateID: String?
    public var name: String
    public var symbol: String
    public var colour: Int
    public var steps: [Step]
    /// The next phase starts by itself; false = it waits for a tap.
    public var autoAdvance: Bool
    public var intention: String
    public var tags: [String]
    public var interruptions: Int
    public var startedAt: Date

    /// Which phase is on.
    public var index: Int
    /// How long the phase on now lasts, with "+1 min" and "more time" in it.
    public var length: TimeInterval
    /// Seconds of the phase on now that had run when it was last started or resumed.
    public var spent: TimeInterval
    /// Running since then; nil = paused, waiting or finished.
    public var since: Date?
    /// The phase on now rang out and the next one waits for a tap.
    public var waiting: Bool
    public var finishedAt: Date?
    /// The last phase was skipped before it counted as done: the session ended early.
    public var cutShort: Bool?
    /// Paused, or waiting for a tap, since then (for the nudge after ten minutes).
    public var idleSince: Date?
    /// The PARAGON task this session is for (0.3). Optional: a run saved by an older version has none.
    public var job: Job?
    /// When he really was in a Pomodoro phase (0.3.1): one stretch per time the clock ran, so pauses, breaks and a
    /// phase left waiting are not in it. nil in a run begun by an older version, which would be missing its first part.
    public var stretches: [Stretch]?
    public struct Stretch: Codable, Equatable, Sendable {
        public var start: Date, end: Date
        public init(start: Date, end: Date) { self.start = start; self.end = end }
    }

    public var focusSec: Double
    public var pomodoros: Int
    public var phasesDone: Int
    /// Seconds of the phase on now already added to `focusSec`.
    var creditedSpent: TimeInterval
    /// The phase on now already counts as done.
    var creditedDone: Bool

    // MARK: Starting

    public init(template: Template, autoAdvance: Bool, intention: String = "", tags: [String]? = nil, now: Date) {
        id = newID("run"); templateID = template.id; name = template.name; symbol = template.symbol; colour = template.colour
        steps = template.steps.filter { $0.seconds > 0 }
        self.autoAdvance = template.autoAdvance ?? autoAdvance
        self.intention = intention.trimmingCharacters(in: .whitespacesAndNewlines)
        self.tags = Tags.clean(tags ?? template.tags)
        interruptions = 0; startedAt = now
        index = 0; length = TimeInterval(steps.first?.seconds ?? 0); spent = 0; since = steps.isEmpty ? nil : now
        waiting = false; finishedAt = steps.isEmpty ? now : nil; idleSince = nil
        focusSec = 0; pomodoros = 0; phasesDone = 0; creditedSpent = 0; creditedDone = false
        stretches = []
    }

    /// One single Pomodoro, no other phases.
    public static func quick(minutes: Int, now: Date) -> Run {
        let m = min(max(minutes, 1), 360)
        let t = Template(id: "quick", name: "\(m) min Pomodoro", symbol: "hourglass", colour: 0, autoAdvance: true, steps: [Step(.focus, minutes: Double(m))], now: now)
        var run = Run(template: t, autoAdvance: true, now: now)
        run.templateID = nil
        return run
    }

    // MARK: Reading

    public var state: State {
        if finishedAt != nil { return .finished }
        if waiting { return .waiting }
        return since == nil ? .paused : .running
    }
    public var step: Step? { steps.indices.contains(index) ? steps[index] : nil }
    public var nextStep: Step? { steps.indices.contains(index + 1) ? steps[index + 1] : nil }
    public var isLastPhase: Bool { index >= steps.count - 1 }
    /// Seconds of the phase on now that have run.
    public func elapsed(_ now: Date) -> TimeInterval {
        guard let since else { return spent }
        return min(length, spent + max(0, now.timeIntervalSince(since)))
    }
    /// Seconds left in the phase on now (0 once it rang out).
    public func remaining(_ now: Date) -> TimeInterval { max(0, length - elapsed(now)) }
    /// When the phase on now ends; nil unless running.
    public var phaseEnd: Date? { since.map { $0.addingTimeInterval(length - spent) } }
    /// 0…1 of the phase on now.
    public func phaseProgress(_ now: Date) -> Double { length > 0 ? min(1, elapsed(now) / length) : 1 }
    /// Seconds left in the whole session: the rest of this phase and all phases after it.
    public func sessionRemaining(_ now: Date) -> TimeInterval {
        guard finishedAt == nil else { return 0 }
        let after = steps.dropFirst(index + 1).reduce(0) { $0 + TimeInterval($1.seconds) }
        return (waiting ? 0 : remaining(now)) + after
    }
    /// When the session ends if nothing is paused from now on.
    public func expectedEnd(_ now: Date) -> Date { finishedAt ?? now.addingTimeInterval(sessionRemaining(now)) }
    /// 0…1 of the whole session, by time.
    public func sessionProgress(_ now: Date) -> Double {
        let total = steps.enumerated().reduce(0.0) { $0 + ($1.offset == index ? length : TimeInterval($1.element.seconds)) }
        guard total > 0 else { return 1 }
        return min(1, max(0, (total - sessionRemaining(now)) / total))
    }
    /// "Pomodoro 2" when a template has several phases with the same name, else the plain name.
    public func title(of i: Int) -> String {
        guard steps.indices.contains(i) else { return "" }
        let t = steps[i].title
        let same = steps.indices.filter { steps[$0].title == t }
        guard same.count > 1, let n = same.firstIndex(of: i) else { return t }
        return "\(t) \(n + 1)"
    }

    // MARK: The clock

    public enum Event: Equatable, Sendable {
        /// A phase rang out and the next one started by itself at that moment.
        case started(index: Int, at: Date)
        /// A phase rang out; the next one waits for a tap.
        case rangOut(index: Int, at: Date)
        /// The last phase rang out.
        case finished(at: Date)
    }

    /// Brings the run up to "now": every phase end that has passed is taken, one after the other (after a sleep
    /// that can be several). Returns what happened, oldest first.
    public mutating func tick(_ now: Date) -> [Event] {
        var events: [Event] = []
        while state == .running, let end = phaseEnd, end <= now {
            mark(end)
            credit(elapsed: length, rangOut: true)
            if isLastPhase {
                since = nil; spent = length; finishedAt = end
                events.append(.finished(at: end))
            } else if autoAdvance {
                enter(index + 1, at: end)
                events.append(.started(index: index, at: end))
            } else {
                since = nil; spent = length; waiting = true; idleSince = end
                events.append(.rangOut(index: index, at: end))
            }
        }
        return events
    }

    /// Every phase end still to come while nothing is paused: the moment, and the phase that ends there.
    /// With "wait for a tap" only the end of the phase on now is known.
    public func comingEnds() -> [(at: Date, index: Int)] {
        guard state == .running, var at = phaseEnd else { return [] }
        var out = [(at: at, index: index)]
        guard autoAdvance else { return out }
        for i in steps.indices.dropFirst(index + 1) {
            at = at.addingTimeInterval(TimeInterval(steps[i].seconds))
            out.append((at, i))
        }
        return out
    }

    // MARK: What he taps

    public mutating func pause(_ now: Date) {
        guard state == .running else { return }
        mark(now)
        spent = elapsed(now); since = nil; idleSince = now
    }
    public mutating func resume(_ now: Date) {
        guard state == .paused else { return }
        since = now; idleSince = nil
    }
    /// "+1 min" / "−1 min": never below one second left.
    public mutating func adjust(by seconds: TimeInterval, _ now: Date) {
        guard state == .running || state == .paused else { return }
        length = max(elapsed(now) + 1, length + seconds)
    }
    /// After a phase rang out: the next phase starts.
    public mutating func startNext(_ now: Date) {
        guard state == .waiting, !isLastPhase else { return }
        enter(index + 1, at: now)
    }
    /// After a phase rang out: "1 min more" reopens it for that long. It is not counted a second time.
    public mutating func extend(by seconds: TimeInterval, _ now: Date) {
        guard state == .waiting || state == .finished, seconds > 0 else { return }
        finishedAt = nil; waiting = false; idleSince = nil
        // (A run skipped to its end by 0.3 says less in `spent` than was counted.) Skipped before it was done: it stays
        // "ended early" until the phase really counts as done.
        spent = max(spent, creditedSpent)
        length = spent + seconds; since = now
    }
    /// Leaves the phase on now and starts another one (skip, back, or a tap in the phase list).
    public mutating func jump(to target: Int, _ now: Date) {
        guard finishedAt == nil, steps.indices.contains(target) else { return }
        mark(now)
        if !waiting { credit(elapsed: elapsed(now), rangOut: false) }
        enter(target, at: now)
    }
    public mutating func skip(_ now: Date) {
        guard finishedAt == nil else { return }
        if isLastPhase {
            mark(now)
            if !waiting { credit(elapsed: elapsed(now), rangOut: false) }
            // What really ran, so "1 min more" goes on from there and never counts the part that was skipped.
            spent = elapsed(now); since = nil; waiting = false; finishedAt = now; cutShort = !creditedDone
        } else { jump(to: index + 1, now) }
    }
    /// Back: the phase on now from its start, or — within its first five seconds — the phase before it.
    public mutating func back(_ now: Date) {
        guard finishedAt == nil else { return }
        jump(to: !waiting && elapsed(now) < 5 && index > 0 ? index - 1 : index, now)
    }
    public mutating func interrupted() { interruptions += 1 }

    /// Ends the session now and hands back what goes into History.
    public mutating func end(_ now: Date) -> Session {
        mark(now)
        if finishedAt == nil, !waiting { credit(elapsed: elapsed(now), rangOut: false) }
        let completed = finishedAt != nil && isLastPhase && cutShort != true
        let ended = finishedAt ?? now
        since = nil; waiting = false; finishedAt = ended
        // The session's id comes from the run's: a session kept twice (the app closed in between) is one line.
        return Session(id: "session_" + (id.hasPrefix("run_") ? String(id.dropFirst(4)) : id), templateID: templateID, name: name, symbol: symbol, colour: colour, startedAt: startedAt, endedAt: ended,
                       focusSec: Int(focusSec.rounded()), pomodoros: pomodoros, phasesDone: phasesDone, phasesTotal: steps.count,
                       completed: completed, intention: intention, tags: tags, interruptions: interruptions, now: now.toMillisecond)
    }
    /// A session is worth keeping when it ran to its end or held at least a minute of focus.
    public static func worthKeeping(_ s: Session) -> Bool { s.completed || s.focusSec >= 60 }

    /// Finished, and nobody pressed Done for ten minutes: kept by itself when the app is opened next. Before that
    /// "1 min more" and the closing note are still what he may want.
    public static let keptAfter: TimeInterval = 600
    public func keepsItself(_ now: Date) -> Bool { finishedAt.map { now.timeIntervalSince($0) >= Run.keptAfter } ?? false }

    // MARK: Inside

    private mutating func enter(_ i: Int, at: Date) {
        index = i; length = TimeInterval(steps[i].seconds); spent = 0; since = at
        waiting = false; idleSince = nil; cutShort = nil; creditedSpent = 0; creditedDone = false
    }

    /// The clock stops, or goes on in another phase, at `at`: what ran until then is one stretch. Called before
    /// `since` changes; nothing when the clock is not running or this is no Pomodoro phase.
    private mutating func mark(_ at: Date) {
        guard let since, step?.knownKind.isFocus == true, let phaseEnd else { return }
        let end = min(at, phaseEnd)
        if end > since { stretches?.append(Stretch(start: since, end: end)) }
    }

    /// Adds what the phase on now has earned since the last time: focus seconds, and "done" once.
    private mutating func credit(elapsed: TimeInterval, rangOut: Bool) {
        guard let step else { return }
        if step.knownKind.isFocus, elapsed > creditedSpent { focusSec += elapsed - creditedSpent }
        creditedSpent = max(creditedSpent, elapsed)
        // Done = at least 80 % of the phase's planned length was really spent in it. A phase cut down with "−1 min"
        // rings out early and does not count; one made longer counts as soon as it rings out.
        _ = rangOut
        if !creditedDone, elapsed >= TimeInterval(step.seconds) * 0.8 {
            creditedDone = true; cutShort = nil
            phasesDone += 1
            if step.knownKind.isFocus { pomodoros += 1 }
        }
    }
}
