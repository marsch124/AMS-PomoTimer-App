import Foundation

// The time worked on a PARAGON task (0.3): one line per kept session in `worked/pomotimer.jsonl` in PARAGON's app
// group. Only the device where the session was kept writes it. The file is PomoTimer's own: PARAGON only reads it
// and remembers the keys it has taken. Lines older than 60 days go; a line this version cannot read stays as it is.

public struct WorkLine: Codable, Equatable, Sendable {
    /// The session's id: the same session never gives two lines.
    public var key: String
    public var project: String?
    public var projectTitle: String?
    public var task: String?
    public var taskID: String?
    /// When the session ended, ISO 8601 in UTC without parts of a second.
    public var end: String
    public var focusMinutes: Int
    public var device: String
    /// The real stretches of focus (0.3.1), oldest first, in whole minutes that add up to `focusMinutes`.
    /// Left out when they are not known: PARAGON then goes by `end` and `focusMinutes`.
    public var runs: [Piece]?
    public struct Piece: Codable, Equatable, Sendable { public var start: String, end: String }

    /// nil when there is nothing to report: no task, or under a minute of focus.
    public init?(_ session: Session, job: Job?, stretches: [Run.Stretch]? = nil, device: String) {
        guard let job, !job.isEmpty, session.focusSec >= 60 else { return nil }
        key = session.id; project = job.project; projectTitle = job.projectTitle; task = job.task; taskID = job.taskID
        end = session.endedAt.formatted(.iso8601)
        focusMinutes = Int((Double(session.focusSec) / 60).rounded())
        self.device = device
        runs = WorkLine.wholeMinutes(stretches ?? [], session, focusMinutes)
    }

    /// PARAGON writes whole minutes and never counts a minute twice. So each stretch starts on its own minute, or
    /// where the one before it stopped, and the lengths are rounded along the sum: a pause of ten seconds, or many
    /// short stretches, cost nothing. nil when the stretches do not fit the session (the device's clock was set back).
    static func wholeMinutes(_ real: [Run.Stretch], _ session: Session, _ focusMinutes: Int) -> [Piece]? {
        let sum = real.reduce(0) { $0 + $1.end.timeIntervalSince($1.start) }
        guard let last = real.last, abs(sum - Double(session.focusSec)) <= 1, last.end <= session.endedAt.addingTimeInterval(1),
              real.allSatisfy({ $0.start < $0.end }), zip(real, real.dropFirst()).allSatisfy({ $0.end <= $1.start }) else { return nil }
        var pieces: [Piece] = [], ran = 0.0, given = 0, free = Date.distantPast
        for (n, stretch) in real.enumerated() {
            ran += stretch.end.timeIntervalSince(stretch.start)
            let upTo = n == real.count - 1 ? focusMinutes : min(focusMinutes, Int((ran / 60).rounded()))
            guard upTo > given else { continue }
            let start = max(free, Date(timeIntervalSince1970: (stretch.start.timeIntervalSince1970 / 60).rounded(.down) * 60))
            free = start.addingTimeInterval(Double(upTo - given) * 60)
            given = upTo
            pieces.append(Piece(start: start.formatted(.iso8601), end: free.formatted(.iso8601)))
        }
        return free <= session.endedAt.addingTimeInterval(60) ? pieces : nil
    }
}

public enum WorkReport {
    public static let folder = "worked"
    public static let file = "pomotimer.jsonl"
    public static let days = 60

    /// The whole new file; nil when every line is in it already. `existing`: what the file holds now.
    public static func adding(_ lines: [WorkLine], to existing: Data?, now: Date) -> Data? {
        let decoder = JSONDecoder(), encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let old = (existing ?? Data()).split(separator: 0x0A).map { Data($0) }
        var keys = Set(old.compactMap { try? decoder.decode(WorkLine.self, from: $0).key })
        let fresh = lines.filter { keys.insert($0.key).inserted }.compactMap { try? encoder.encode($0) }
        guard !fresh.isEmpty else { return nil }
        let oldest = now.addingTimeInterval(-Double(days) * 86_400)
        let kept = old.filter { raw in
            guard let line = try? decoder.decode(WorkLine.self, from: raw), let end = try? Date(line.end, strategy: .iso8601) else { return true }
            return end >= oldest
        }
        var out = Data()
        for line in kept + fresh { out.append(line); out.append(0x0A) }
        return out
    }
}

/// What this app can do for the others: `abilities/pomotimer.json` in PARAGON's app group, `{build, can}`.
public enum AppAbilities {
    public static let folder = "abilities"
    public static let file = "pomotimer.json"
    /// `taskStart`: a start link may carry task, taskID, project and title. `report`: the time comes back in
    /// `worked/pomotimer.jsonl`. A word goes in here in the same commit as the code that keeps its promise.
    public static let can = ["taskStart", "report"]
    private struct Said: Codable, Equatable { var build: Int; var can: [String] }

    /// What to write; nil when the file says exactly this already.
    public static func data(build: Int, existing: Data?) -> Data? {
        let mine = Said(build: build, can: can)
        if let existing, let said = try? JSONDecoder().decode(Said.self, from: existing), said == mine { return nil }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        return try? encoder.encode(mine)
    }
}
