import Foundation

// The figures History and the first screen show. A session counts on the day it started.

public enum Stats {
    public struct Sum: Equatable, Sendable {
        public var pomodoros = 0, focusSec = 0, sessions = 0
        public init(pomodoros: Int = 0, focusSec: Int = 0, sessions: Int = 0) {
            self.pomodoros = pomodoros; self.focusSec = focusSec; self.sessions = sessions
        }
        mutating func add(_ s: Session) { pomodoros += s.pomodoros; focusSec += s.focusSec; sessions += 1 }
    }

    public static func sum(_ sessions: [Session]) -> Sum {
        var out = Sum()
        for s in sessions where !s.isRemoved { out.add(s) }
        return out
    }
    public static func byDay(_ sessions: [Session], calendar: Calendar = .current) -> [String: Sum] {
        var out: [String: Sum] = [:]
        for s in sessions where !s.isRemoved { out[Day.text(s.startedAt, calendar: calendar), default: Sum()].add(s) }
        return out
    }
    public static func today(_ sessions: [Session], now: Date = Date(), calendar: Calendar = .current) -> Sum {
        byDay(sessions, calendar: calendar)[Day.text(now, calendar: calendar)] ?? Sum()
    }
    /// From Monday (or whatever the calendar's week starts with) of this week up to now.
    public static func thisWeek(_ sessions: [Session], now: Date = Date(), calendar: Calendar = .current) -> [Session] {
        guard let week = calendar.dateInterval(of: .weekOfYear, for: now) else { return [] }
        return sessions.filter { !$0.isRemoved && $0.startedAt >= week.start && $0.startedAt < week.end }
    }

    /// Days in a row with at least one Pomodoro. A day that has none yet does not break the row before it:
    /// the current row counts back from today, or from yesterday while today is still empty.
    public static func streak(_ sessions: [Session], now: Date = Date(), calendar: Calendar = .current) -> (current: Int, longest: Int) {
        let days = Set(byDay(sessions, calendar: calendar).filter { $0.value.pomodoros > 0 }.keys)
        guard !days.isEmpty else { return (0, 0) }
        var current = 0
        var cursor = Day.text(now, calendar: calendar)
        if !days.contains(cursor), let y = Day.adding(cursor, days: -1, calendar: calendar) { cursor = y }
        while days.contains(cursor) {
            current += 1
            guard let before = Day.adding(cursor, days: -1, calendar: calendar) else { break }
            cursor = before
        }
        var longest = 0, run = 0
        var last: String?
        for d in days.sorted() {
            if let last, Day.adding(last, days: 1, calendar: calendar) == d { run += 1 } else { run = 1 }
            longest = max(longest, run); last = d
        }
        return (current, max(longest, current))
    }

    public struct DayBar: Equatable, Identifiable, Sendable {
        public var day: String
        public var focusSec: Int
        public var pomodoros: Int
        public var id: String { day }
    }
    /// The last `days` days up to today, oldest first — one bar a day.
    public static func lastDays(_ sessions: [Session], days: Int = 28, now: Date = Date(), calendar: Calendar = .current) -> [DayBar] {
        let all = byDay(sessions, calendar: calendar)
        let today = Day.text(now, calendar: calendar)
        return (0..<days).reversed().compactMap { back in
            guard let d = Day.adding(today, days: -back, calendar: calendar) else { return nil }
            let s = all[d] ?? Sum()
            return DayBar(day: d, focusSec: s.focusSec, pomodoros: s.pomodoros)
        }
    }
    /// Focus seconds by hour of the day (24 values). A session's focus is spread evenly over the hours it ran
    /// through: the app keeps one focus figure per session, not one per minute.
    public static func byHour(_ sessions: [Session], calendar: Calendar = .current) -> [Int] {
        var out = Array(repeating: 0.0, count: 24)
        for s in sessions where !s.isRemoved && s.focusSec > 0 {
            let end = min(max(s.endedAt, s.startedAt.addingTimeInterval(1)), s.startedAt.addingTimeInterval(86_400))
            let total = end.timeIntervalSince(s.startedAt)
            var at = s.startedAt
            while at < end {
                let next = min(end, calendar.dateInterval(of: .hour, for: at)?.end ?? end)
                guard next > at else { break }
                out[calendar.component(.hour, from: at)] += Double(s.focusSec) * next.timeIntervalSince(at) / total
                at = next
            }
        }
        return out.map { Int($0.rounded()) }
    }
    /// Focus seconds per tag this week, most first.
    public static func tagsThisWeek(_ sessions: [Session], now: Date = Date(), calendar: Calendar = .current) -> [(tag: String, focusSec: Int)] {
        var out: [String: Int] = [:]
        for s in thisWeek(sessions, now: now, calendar: calendar) { for t in Tags.clean(s.tags) { out[t, default: 0] += s.focusSec } }
        return out.filter { $0.value > 0 }.sorted { ($1.value, $0.key) < ($0.value, $1.key) }.map { ($0.key, $0.value) }
    }
}

/// "25 min", "1 h 05", "45 s" — how long something lasts.
public enum Span {
    public static func text(_ seconds: Int) -> String {
        if seconds < 60 { return "\(max(0, seconds)) s" }
        let m = Int((Double(seconds) / 60).rounded())
        if m < 60 { return "\(m) min" }
        return "\(m / 60) h " + String(format: "%02d", m % 60)
    }
    /// "18:42" or "1:05:00" — a countdown.
    public static func clock(_ seconds: TimeInterval) -> String {
        let s = Int(seconds.rounded(.up))
        return s >= 3600 ? String(format: "%d:%02d:%02d", s / 3600, (s / 60) % 60, s % 60) : String(format: "%d:%02d", s / 60, s % 60)
    }
}
