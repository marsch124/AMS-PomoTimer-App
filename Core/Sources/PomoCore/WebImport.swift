import Foundation

// Brings in a backup file of the old web app ("AMS PomoTimer", its Settings › Export). Templates he made
// himself, every session in its History and the daily goal come across. Ids are derived from the web app's own,
// so bringing the same file in twice adds nothing, and something removed here afterwards stays removed.

public enum WebImport {
    public struct Found: Equatable, Sendable {
        public var templates: [Template] = []
        public var sessions: [Session] = []
        public var dailyGoal: Int?
    }
    public struct Added: Equatable, Sendable {
        public var templates = 0, sessions = 0
        public var goal = false
        public init(templates: Int = 0, sessions: Int = 0, goal: Bool = false) { self.templates = templates; self.sessions = sessions; self.goal = goal }
        public var nothing: Bool { templates == 0 && sessions == 0 && !goal }
    }

    static let symbols = ["tomato": "hourglass", "clock": "clock.fill", "target": "square.grid.2x2.fill", "book": "book.fill", "laptop": "laptopcomputer", "pen": "pencil",
                          "lotus": "leaf.fill", "coffee": "graduationcap.fill", "moon": "star.fill", "flame": "bolt.fill", "brain": "brain.head.profile",
                          "star": "star.fill", "heart": "heart.fill", "music": "music.note", "run": "figure.run"]
    /// The web app's colours → the nearest of this app's (its red-pink becomes plum: red is for alarms only).
    static let colours = ["#FF2E63": 2, "#FF7A00": 3, "#FFB800": 3, "#2EE86B": 4, "#22D3EE": 0, "#3B82F6": 0, "#B44CFF": 1, "#FF4FD8": 2]

    /// Reads a backup file; nil when it is not one of the web app's.
    public static func read(_ bytes: Data) -> Found? {
        guard let root = (try? JSONSerialization.jsonObject(with: bytes)) as? [String: Any],
              (root["app"] as? String)?.lowercased().contains("pomotimer") == true else { return nil }
        var found = Found()
        // A moment outside 2000…2100 is not a real one (and one far out could not be written to the file).
        func date(_ v: Any?) -> Date? {
            guard let ms = (v as? NSNumber)?.doubleValue, ms.isFinite, ms > 946_684_800_000, ms < 4_102_444_800_000 else { return nil }
            return Date(timeIntervalSince1970: ms / 1000).toMillisecond
        }
        func text(_ v: Any?) -> String { (v as? String) ?? "" }
        func symbol(_ v: Any?) -> String { symbols[text(v)] ?? "hourglass" }
        func colour(_ v: Any?) -> Int { colours[text(v).uppercased()] ?? 0 }

        for (n, raw) in ((root["templates"] as? [[String: Any]]) ?? []).enumerated() {
            guard let id = raw["id"] as? String, (raw["builtin"] as? Bool) != true else { continue }
            let steps: [Step] = ((raw["steps"] as? [[String: Any]]) ?? []).enumerated().compactMap { i, s in
                guard let kind = PhaseKind(rawValue: text(s["type"])), let sec = (s["seconds"] as? NSNumber)?.intValue, sec > 0 else { return nil }
                var step = Step(id: "web_\(id)_\(i)", kind)
                step.seconds = min(max(sec, Step.seconds.lowerBound), Step.seconds.upperBound)
                step.label = text(s["label"]) == kind.title ? "" : text(s["label"])
                return step
            }
            guard !steps.isEmpty else { continue }
            let made = date(raw["createdAt"]) ?? Date(timeIntervalSince1970: 1)
            var t = Template(id: "web_" + id, name: text(raw["name"]), symbol: symbol(raw["icon"]), colour: colour(raw["color"]),
                             autoAdvance: raw["autoAdvance"] as? Bool, steps: steps, tags: Tags.clean((raw["tags"] as? [String]) ?? []), order: 100 + n, now: made)
            t.meta.modifiedAt = date(raw["updatedAt"]) ?? made
            found.templates.append(t)
        }
        for raw in (root["history"] as? [[String: Any]]) ?? [] {
            guard let id = raw["id"] as? String, let started = date(raw["startedAt"]) else { continue }
            let ended = date(raw["endedAt"]) ?? started
            func int(_ k: String) -> Int { max(0, (raw[k] as? NSNumber)?.intValue ?? 0) }
            var s = Session(id: "web_" + id, templateID: (raw["templateId"] as? String).map { "web_" + $0 }, name: text(raw["name"]),
                            symbol: symbol(raw["icon"]), colour: colour(raw["color"]), startedAt: started, endedAt: max(ended, started),
                            focusSec: int("focusSec"), pomodoros: int("pomodoros"), phasesDone: int("phasesDone"), phasesTotal: int("phasesTotal"),
                            completed: (raw["completed"] as? Bool) ?? true, intention: text(raw["intention"]),
                            tags: Tags.clean((raw["tags"] as? [String]) ?? []), interruptions: int("interruptions"), note: text(raw["note"]), now: ended)
            s.meta.createdAt = started
            found.sessions.append(s)
        }
        if let goal = ((root["settings"] as? [String: Any])?["dailyGoal"] as? NSNumber)?.intValue, Prefs.goals.contains(goal) { found.dailyGoal = goal }
        return found
    }
}

public extension PomoData {
    /// Adds what a web backup holds and this copy does not know yet (by id; a removed record is known).
    /// The daily goal comes across only while nothing is set here, and with the oldest stamp there is: whatever
    /// he sets by hand, on any device, wins over it.
    func bringingIn(_ found: WebImport.Found) -> (data: PomoData, added: WebImport.Added) {
        var out = self
        var added = WebImport.Added()
        let haveT = Set(templates.map(\.id)), haveS = Set(sessions.map(\.id))
        for t in found.templates where !haveT.contains(t.id) { out.templates.append(t); added.templates += 1 }
        for s in found.sessions where !haveS.contains(s.id) { out.sessions.append(s); added.sessions += 1 }
        if let goal = found.dailyGoal, prefs.isEmpty {
            out.prefs.append(Prefs(dailyGoal: goal, now: Date(timeIntervalSince1970: 1))); added.goal = true
        }
        return (out, added)
    }
}
