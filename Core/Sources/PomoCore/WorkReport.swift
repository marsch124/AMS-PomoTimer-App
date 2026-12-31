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

    /// nil when there is nothing to report: no task, or under a minute of focus.
    public init?(_ session: Session, job: Job?, device: String) {
        guard let job, !job.isEmpty, session.focusSec >= 60 else { return nil }
        key = session.id; project = job.project; projectTitle = job.projectTitle; task = job.task; taskID = job.taskID
        end = session.endedAt.formatted(.iso8601)
        focusMinutes = Int((Double(session.focusSec) / 60).rounded())
        self.device = device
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
