import Foundation

// Invented data for pictures and screen tests (`-demo`). Nothing here is anyone's real history.
public extension PomoData {
    static func sample(now: Date = Date(), calendar: Calendar = .current) -> PomoData {
        var d = PomoData().withBuiltIns()
        let own = Template(id: "sample_block", name: "Morning block", symbol: "book.fill", colour: 1,
                           steps: [Step(id: "sb0", .startup, minutes: 2), Step(id: "sb1", .prep, minutes: 3), Step(id: "sb2", .focus, minutes: 30),
                                   Step(id: "sb3", .pause, minutes: 5), Step(id: "sb4", .focus, minutes: 30), Step(id: "sb5", .pause, minutes: 5),
                                   Step(id: "sb6", .focus, minutes: 30), Step(id: "sb7", .cooldown, minutes: 5)],
                           tags: ["writing"], order: 5, now: now.addingTimeInterval(-40 * 86400))
        d.templates.append(own)
        let start = calendar.startOfDay(for: now)
        // (days back, hour, minute, template, pomodoros, focus minutes, intention, tags, interruptions, note)
        let rows: [(Int, Int, Int, String, Int, Int, String, [String], Int, String)] = [
            (0, 8, 10, "Classic Pomodoro", 2, 50, "Plan the garden beds", ["planning"], 0, "Both rounds went well."),
            (1, 9, 0, "Morning block", 3, 90, "Chapter four, first draft", ["writing"], 1, ""),
            (1, 14, 30, "Short Burst", 2, 30, "Inbox to zero", ["admin"], 0, ""),
            (2, 8, 40, "Classic Pomodoro", 2, 50, "Read the manual", ["reading"], 0, "Slow start, good finish."),
            (4, 10, 15, "Deep Work 50/10", 2, 100, "Sketch the bookshelf", ["creative"], 2, ""),
            (5, 8, 5, "Single Pomodoro", 1, 25, "", [], 0, ""),
            (8, 9, 20, "Morning block", 3, 90, "Chapter three, edits", ["writing"], 0, ""),
            (9, 15, 0, "Classic Pomodoro", 1, 31, "Tax papers", ["admin"], 1, "Stopped early."),
            (12, 8, 30, "Four Pomodoros", 4, 100, "Study for the boat licence", ["study"], 0, ""),
            (16, 11, 0, "Short Burst", 2, 30, "Letters", ["writing"], 0, ""),
            (20, 9, 45, "Classic Pomodoro", 2, 50, "Photo sorting", ["creative"], 0, ""),
        ]
        for (i, r) in rows.enumerated() {
            guard let day = calendar.date(byAdding: .day, value: -r.0, to: start),
                  let at = calendar.date(bySettingHour: r.1, minute: r.2, second: 0, of: day), at < now else { continue }
            let t = d.template(named: r.3)
            d.sessions.append(Session(id: "sample_s\(i)", templateID: t?.id, name: r.3, symbol: t?.symbol ?? "hourglass", colour: t?.colour ?? 0,
                                      startedAt: at, endedAt: at.addingTimeInterval(TimeInterval(r.5 * 60 + 900)), focusSec: r.5 * 60, pomodoros: r.4,
                                      phasesDone: t?.steps.count ?? 1, phasesTotal: t?.steps.count ?? 1, completed: r.9 != "Stopped early.",
                                      intention: r.6, tags: r.7, interruptions: r.8, note: r.9, now: at))
        }
        d.prefs = [Prefs(dailyGoal: 4, autoAdvance: true, now: now.addingTimeInterval(-40 * 86400))]
        return d
    }
}
