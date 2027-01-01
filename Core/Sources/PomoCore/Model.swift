import Foundation

// Everything AMS PomoTimer stores. One file in iCloud (`pomo.json`), merged record by record.
// 🚨 A new stored field anywhere in here: raise `PomoData.currentFormat` by one in the same version.
// 🚨 Nothing real ever lives in this repository: every example, test and picture uses invented values.

/// What every record carries.
public struct Meta: Codable, Equatable, Sendable {
    public var createdAt: Date
    public var modifiedAt: Date
    /// Removed records stay as a tombstone so the removal reaches the other devices.
    public var deletedAt: Date?
    public init(now: Date = .stamp) { createdAt = now; modifiedAt = now; deletedAt = nil }
    enum CodingKeys: String, CodingKey { case createdAt, modifiedAt, deletedAt }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        createdAt = try c.get(.createdAt, Date(timeIntervalSince1970: 0))
        modifiedAt = try c.get(.modifiedAt, createdAt)
        deletedAt = try c.opt(.deletedAt)
    }
    public mutating func touch(_ now: Date = .stamp) { modifiedAt = now }
    /// The stamp of something the app itself put there and nobody has touched (a built-in template).
    public static let untouched = Date(timeIntervalSince1970: 0)
}

// MARK: - Phases

/// The six kinds of phase a session is made of. Each has its own colour, symbol and chime.
public enum PhaseKind: String, CaseIterable, Identifiable, Sendable {
    case startup, prep, focus, pause, longbreak, cooldown
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .startup: "Start-up"
        case .prep: "Preparation"
        case .focus: "Pomodoro"
        case .pause: "Pause"
        case .longbreak: "Long break"
        case .cooldown: "Cool-down"
        }
    }
    /// SF Symbol.
    public var symbol: String {
        switch self {
        case .startup: "sunrise.fill"
        case .prep: "list.clipboard.fill"
        case .focus: "timer"
        case .pause: "cup.and.saucer.fill"
        case .longbreak: "figure.walk"
        case .cooldown: "moon.fill"
        }
    }
    /// The phase's colour by day. Never red (alarms only), never teal.
    public var hex: String {
        switch self {
        case .startup: "D98A00"
        case .prep: "C2388F"
        case .focus: "2563EB"
        case .pause: "1F9D55"
        case .longbreak: "8B6FE8"
        case .cooldown: "4338CA"
        }
    }
    public var usualSeconds: Int {
        switch self {
        case .startup: 120
        case .prep: 180
        case .focus: 1500
        case .pause: 300
        case .longbreak: 900
        case .cooldown: 300
        }
    }
    public var isFocus: Bool { self == .focus }
    /// The chime's file name in the app (without ".wav").
    public var chime: String { "chime-" + rawValue }
}

/// One phase of a template: its kind, its name and how long it lasts.
public struct Step: Codable, Equatable, Identifiable, Sendable {
    public static let seconds = 5...(6 * 3600)
    public var id: String
    /// A `PhaseKind` raw value.
    public var kind: String
    /// His own name; empty = the kind's name.
    public var label: String
    public var seconds: Int

    public init(id: String = newID("step"), _ kind: PhaseKind, minutes: Double? = nil, label: String = "") {
        self.id = id; self.kind = kind.rawValue; self.label = label
        seconds = minutes.map { Int(($0 * 60).rounded()) } ?? kind.usualSeconds
    }
    enum CodingKeys: String, CodingKey { case id, kind, label, seconds }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.get(.id, newID("step"))
        kind = try c.get(.kind, PhaseKind.focus.rawValue); label = try c.get(.label, "")
        seconds = try c.get(.seconds, 1500)
    }
    public var knownKind: PhaseKind { PhaseKind(rawValue: kind) ?? .focus }
    public var title: String {
        let own = label.trimmingCharacters(in: .whitespaces)
        return own.isEmpty ? knownKind.title : own
    }
}

// MARK: - A template

public struct Template: Record, Sendable {
    public static let kindName = "Template"
    /// The symbols a template can have (SF Symbols). None of them is a phase's symbol or another sign of the app.
    public static let symbols = ["hourglass", "clock.fill", "square.grid.2x2.fill", "book.fill", "laptopcomputer", "pencil", "leaf.fill", "graduationcap.fill",
                                 "paintbrush.fill", "bolt.fill", "brain.head.profile", "star.fill", "heart.fill", "music.note", "figure.run"]
    /// The colours a template can have (day). Never red, never teal.
    public static let colours = ["2563EB", "7C3AED", "C2388F", "D98A00", "1F9D55", "8B5E34", "4338CA", "5B6B7F"]

    public var id: String
    public var meta: Meta
    public var name: String
    /// An SF Symbol name.
    public var symbol: String
    /// Which of the template colours (0, 1, 2 …).
    public var colour: Int
    /// nil = as Settings says; true = the next phase starts by itself; false = it waits for a tap.
    public var autoAdvance: Bool?
    public var steps: [Step]
    public var tags: [String]
    /// His own order on the first screen.
    public var order: Int

    public init(id: String = newID("template"), name: String = "", symbol: String = "hourglass", colour: Int = 0, autoAdvance: Bool? = nil,
                steps: [Step] = [], tags: [String] = [], order: Int = 0, now: Date = .stamp) {
        self.id = id; meta = Meta(now: now); self.name = name; self.symbol = symbol; self.colour = colour
        self.autoAdvance = autoAdvance; self.steps = steps; self.tags = tags; self.order = order
    }
    enum CodingKeys: String, CodingKey { case id, meta, name, symbol, colour, autoAdvance, steps, tags, order }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        meta = try c.get(.meta, Meta(now: Meta.untouched))
        name = try c.get(.name, ""); symbol = try c.get(.symbol, "hourglass"); colour = try c.get(.colour, 0)
        autoAdvance = try c.opt(.autoAdvance); steps = try c.get(.steps, []); tags = try c.get(.tags, []); order = try c.get(.order, 0)
    }
    public var hex: String { Template.colours[((colour % Template.colours.count) + Template.colours.count) % Template.colours.count] }
    public var totalSeconds: Int { steps.reduce(0) { $0 + $1.seconds } }
    public var pomodoros: Int { steps.filter { $0.knownKind.isFocus }.count }
    public var isBuiltIn: Bool { id.hasPrefix("builtin_") }

    /// The same template with another number of Pomodoros (for one run): what comes before the first Pomodoro and
    /// after the last one stays; in between are `count` Pomodoros like the first, with pauses like the first pause.
    public func withPomodoros(_ count: Int) -> Template {
        guard let first = steps.firstIndex(where: { $0.knownKind.isFocus }), let last = steps.lastIndex(where: { $0.knownKind.isFocus }) else { return self }
        let n = min(max(count, 1), 12)
        guard n != pomodoros else { return self }
        let focus = steps[first]
        let pause = steps[first...last].first { !$0.knownKind.isFocus } ?? Step(.pause)
        var middle: [Step] = []
        for i in 0..<n {
            if i > 0 { var p = pause; p.id = newID("step"); middle.append(p) }
            var f = focus; f.id = newID("step"); middle.append(f)
        }
        var out = self
        out.steps = Array(steps[..<first]) + middle + Array(steps[(last + 1)...])
        return out
    }
    /// Put there by the app and never changed by anyone.
    public var isUntouched: Bool { isBuiltIn && meta.modifiedAt == Meta.untouched && meta.deletedAt == nil }

    /// The five templates every device starts with. Their ids and stamps are the same everywhere, so two devices
    /// never end up with two of each, and any change or removal made by hand wins over them.
    public static var builtIns: [Template] {
        func make(_ key: String, _ name: String, _ symbol: String, _ colour: Int, _ order: Int, _ steps: [(PhaseKind, Double, String)]) -> Template {
            let list = steps.enumerated().map { Step(id: "builtin_\(key)_\($0.offset)", $0.element.0, minutes: $0.element.1, label: $0.element.2) }
            return Template(id: "builtin_" + key, name: name, symbol: symbol, colour: colour, steps: list, order: order, now: Meta.untouched)
        }
        return [
            make("classic", "Classic Pomodoro", "hourglass", 0, 0, [(.startup, 2, ""), (.prep, 3, ""), (.focus, 25, ""), (.pause, 5, ""), (.focus, 25, ""), (.cooldown, 5, "")]),
            make("four", "Four Pomodoros", "square.grid.2x2.fill", 3, 1, [(.startup, 2, ""), (.prep, 3, ""), (.focus, 25, ""), (.pause, 5, ""), (.focus, 25, ""), (.pause, 5, ""),
                                                           (.focus, 25, ""), (.longbreak, 15, ""), (.focus, 25, ""), (.cooldown, 5, "")]),
            make("deep", "Deep Work 50/10", "brain.head.profile", 6, 2, [(.startup, 2, ""), (.prep, 5, ""), (.focus, 50, "Focus"), (.pause, 10, ""), (.focus, 50, "Focus"), (.cooldown, 10, "")]),
            make("burst", "Short Burst", "bolt.fill", 2, 3, [(.prep, 1, ""), (.focus, 15, ""), (.pause, 3, ""), (.focus, 15, ""), (.cooldown, 2, "")]),
            make("single", "Single Pomodoro", "clock.fill", 1, 4, [(.prep, 1, ""), (.focus, 25, ""), (.cooldown, 2, "")]),
        ]
    }
}

// MARK: - A session that was run

public struct Session: Record, Sendable {
    public static let kindName = "Session"
    public var id: String
    public var meta: Meta
    public var templateID: String?
    /// The template's name when it ran.
    public var name: String
    public var symbol: String
    public var colour: Int
    public var startedAt: Date
    public var endedAt: Date
    /// Seconds really spent in Pomodoro phases.
    public var focusSec: Int
    public var pomodoros: Int
    public var phasesDone: Int
    public var phasesTotal: Int
    /// Ran to the end of its last phase.
    public var completed: Bool
    /// What he meant to work on.
    public var intention: String
    public var tags: [String]
    public var interruptions: Int
    /// The closing note.
    public var note: String

    public init(id: String = newID("session"), templateID: String? = nil, name: String, symbol: String = "hourglass", colour: Int = 0,
                startedAt: Date, endedAt: Date, focusSec: Int, pomodoros: Int, phasesDone: Int = 0, phasesTotal: Int = 0, completed: Bool = true,
                intention: String = "", tags: [String] = [], interruptions: Int = 0, note: String = "", now: Date = .stamp) {
        self.id = id; meta = Meta(now: now); self.templateID = templateID; self.name = name; self.symbol = symbol; self.colour = colour
        self.startedAt = startedAt; self.endedAt = endedAt; self.focusSec = focusSec; self.pomodoros = pomodoros
        self.phasesDone = phasesDone; self.phasesTotal = phasesTotal; self.completed = completed
        self.intention = intention; self.tags = tags; self.interruptions = interruptions; self.note = note
    }
    enum CodingKeys: String, CodingKey { case id, meta, templateID, name, symbol, colour, startedAt, endedAt, focusSec, pomodoros, phasesDone, phasesTotal, completed, intention, tags, interruptions, note }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        meta = try c.get(.meta, Meta(now: Meta.untouched))
        templateID = try c.opt(.templateID)
        name = try c.get(.name, ""); symbol = try c.get(.symbol, "hourglass"); colour = try c.get(.colour, 0)
        startedAt = try c.decode(Date.self, forKey: .startedAt)
        endedAt = try c.get(.endedAt, startedAt)
        focusSec = try c.get(.focusSec, 0); pomodoros = try c.get(.pomodoros, 0)
        phasesDone = try c.get(.phasesDone, 0); phasesTotal = try c.get(.phasesTotal, 0); completed = try c.get(.completed, true)
        intention = try c.get(.intention, ""); tags = try c.get(.tags, []); interruptions = try c.get(.interruptions, 0); note = try c.get(.note, "")
    }
    public var hex: String { Template.colours[((colour % Template.colours.count) + Template.colours.count) % Template.colours.count] }
}

// MARK: - What he set for every device

/// The few settings that belong to him, not to one device. One record, id "prefs".
public struct Prefs: Record, Sendable {
    public static let kindName = "Settings"
    public static let goals = 0...16
    public var id: String
    public var meta: Meta
    /// Pomodoros a day; 0 = no goal.
    public var dailyGoal: Int
    /// The next phase starts by itself (a template can say otherwise).
    public var autoAdvance: Bool

    public init(dailyGoal: Int = 4, autoAdvance: Bool = true, now: Date = .stamp) {
        id = "prefs"; meta = Meta(now: now); self.dailyGoal = dailyGoal; self.autoAdvance = autoAdvance
    }
    enum CodingKeys: String, CodingKey { case id, meta, dailyGoal, autoAdvance }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        id = try c.get(.id, "prefs")
        meta = try c.get(.meta, Meta(now: Meta.untouched))
        dailyGoal = try c.get(.dailyGoal, 4); autoAdvance = try c.get(.autoAdvance, true)
    }
}

/// Tags: lower case, short, no doubles, six at most.
public enum Tags {
    public static let suggested = ["work", "study", "admin", "writing", "reading", "planning", "creative", "health"]
    /// What the tag list offers: the suggested ones, then the ones used before, then any on this page that are
    /// neither. No doubles.
    public static func choices(known: [String], extra: [String]) -> [String] {
        var seen = Set<String>()
        return (suggested + known + extra).filter { seen.insert($0).inserted }
    }
    public static func clean(_ list: [String]) -> [String] {
        var out: [String] = []
        for t in list {
            let v = String(t.lowercased().split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" }).joined(separator: " ").prefix(20))
            if !v.isEmpty, !out.contains(v) { out.append(v) }
        }
        return Array(out.prefix(6))
    }
}

// MARK: - The whole file

public struct PomoData: Codable, Equatable, Sendable {
    public static let currentFormat = 1
    public var format: Int
    public var templates: [Template]
    public var sessions: [Session]
    public var prefs: [Prefs]
    /// Records this version could not read, kept exactly as they were in the file and written back untouched.
    public var unreadableTemplates: [JSONValue]
    public var unreadableSessions: [JSONValue]
    public var unreadablePrefs: [JSONValue]

    public init(templates: [Template] = [], sessions: [Session] = [], prefs: [Prefs] = []) {
        format = PomoData.currentFormat
        self.templates = templates; self.sessions = sessions; self.prefs = prefs
        unreadableTemplates = []; unreadableSessions = []; unreadablePrefs = []
    }
    enum CodingKeys: String, CodingKey { case format, templates, sessions, prefs }
    public init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        format = try c.get(.format, 1)
        let t: (items: [Template], unreadable: [JSONValue]) = try c.lossy(.templates)
        let s: (items: [Session], unreadable: [JSONValue]) = try c.lossy(.sessions)
        let p: (items: [Prefs], unreadable: [JSONValue]) = try c.lossy(.prefs)
        templates = t.items; unreadableTemplates = t.unreadable
        sessions = s.items; unreadableSessions = s.unreadable
        prefs = p.items; unreadablePrefs = p.unreadable
    }
    public func encode(to e: Encoder) throws {
        var c = e.container(keyedBy: CodingKeys.self)
        try c.encode(max(format, PomoData.currentFormat), forKey: .format)
        var t = c.nestedUnkeyedContainer(forKey: .templates)
        for x in templates { try t.encode(x) }; for x in unreadableTemplates { try t.encode(x) }
        var s = c.nestedUnkeyedContainer(forKey: .sessions)
        for x in sessions { try s.encode(x) }; for x in unreadableSessions { try s.encode(x) }
        var p = c.nestedUnkeyedContainer(forKey: .prefs)
        for x in prefs { try p.encode(x) }; for x in unreadablePrefs { try p.encode(x) }
    }

    /// A file written by a newer version of the app: this version shows it but never writes over it.
    public var isFromNewerVersion: Bool { format > PomoData.currentFormat }

    /// In his order, then by name.
    public var liveTemplates: [Template] {
        templates.filter { !$0.isRemoved }.sorted { ($0.order, $0.name.lowercased(), $0.id) < ($1.order, $1.name.lowercased(), $1.id) }
    }
    public func template(_ id: String) -> Template? { templates.first { $0.id == id && !$0.isRemoved } }
    public func template(named name: String) -> Template? {
        let want = name.trimmingCharacters(in: .whitespaces).lowercased()
        return liveTemplates.first { $0.name.trimmingCharacters(in: .whitespaces).lowercased() == want }
    }
    public func session(_ id: String) -> Session? { sessions.first { $0.id == id && !$0.isRemoved } }
    /// Newest first.
    public var liveSessions: [Session] {
        sessions.filter { !$0.isRemoved }.sorted { ($0.startedAt, $0.id) > ($1.startedAt, $1.id) }
    }
    /// What he set, or the usual values when he has set nothing yet.
    public var settings: Prefs { prefs.first { $0.id == "prefs" && !$0.isRemoved } ?? Prefs(now: Meta.untouched) }
    /// Every tag on a template or a session, most used first.
    public var allTags: [String] {
        var count: [String: Int] = [:]
        for t in liveTemplates { for x in Tags.clean(t.tags) { count[x, default: 0] += 1 } }
        for s in liveSessions { for x in Tags.clean(s.tags) { count[x, default: 0] += 1 } }
        return count.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map(\.key)
    }

    /// With every built-in template this copy does not know yet (a removed one is known: it keeps its tombstone).
    public func withBuiltIns() -> PomoData {
        var out = self
        let have = Set(templates.map(\.id))
        out.templates.append(contentsOf: Template.builtIns.filter { !have.contains($0.id) })
        return out
    }
    /// The built-in templates as they were at the start, stamped now so they hold on every device.
    public func restoringBuiltIns(now: Date = .stamp) -> PomoData {
        var out = self
        for var fresh in Template.builtIns {
            fresh.meta = Meta(now: now)
            if let i = out.templates.firstIndex(where: { $0.id == fresh.id }) {
                fresh.meta.createdAt = out.templates[i].meta.createdAt
                out.templates[i] = fresh
            } else { out.templates.append(fresh) }
        }
        return out
    }

    /// Two copies of the file become one: the newest change of each record wins.
    public static func merged(_ a: PomoData, _ b: PomoData) -> PomoData {
        var out = a
        out.format = max(a.format, b.format)
        out.templates = mergeRecords(a.templates, b.templates)
        out.sessions = mergeRecords(a.sessions, b.sessions)
        out.prefs = mergeRecords(a.prefs, b.prefs)
        out.unreadableTemplates = keepOnce(a.unreadableTemplates + b.unreadableTemplates)
        out.unreadableSessions = keepOnce(a.unreadableSessions + b.unreadableSessions)
        out.unreadablePrefs = keepOnce(a.unreadablePrefs + b.unreadablePrefs)
        return out
    }
    private static func keepOnce(_ list: [JSONValue]) -> [JSONValue] {
        var out: [JSONValue] = []
        for v in list where !out.contains(v) { out.append(v) }
        return out
    }
}
