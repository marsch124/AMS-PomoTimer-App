import Foundation

// "How it works" as data, so a test can check it (one short sentence per line, 2–5 lines a part).
// The screens only draw it. The truth is the code: a line describes only what is on a screen in this version.
// 0.1 has words and signs only; pictures of the real screens follow (they are paused for every app until 31 Dec 2026).

public enum Guide {
    public static let appVersion = "0.3.3"

    /// One mark or colour with its meaning in a few plain words.
    public struct Sign: Sendable, Equatable, Identifiable {
        public let id: String
        public let symbol: String
        public let hex: String
        public let name: String
        public let meaning: String
        public init(id: String, symbol: String, hex: String, name: String, meaning: String) {
            self.id = id; self.symbol = symbol; self.hex = hex; self.name = name; self.meaning = meaning
        }
    }

    public struct Part: Sendable, Equatable, Identifiable {
        public let id: String
        public let title: String
        /// An SF Symbol.
        public let symbol: String
        public let hex: String
        public let lines: [String]
    }

    /// The colours of the parts (day). The app's Theme uses the same values.
    public enum Hex {
        /// The timer and everything you start.
        public static let timer = PhaseKind.focus.hex
        public static let templates = "7C3AED"
        public static let history = "1F9D55"
        public static let goal = "D98A00"
        public static let alerts = "C2388F"
        public static let storage = "5B6B7F"
        /// Alarms only: something could not be saved or read, and Remove.
        public static let alarm = "D92D20"
    }

    public static let parts: [Part] = [
        Part(id: "start", title: "Start a session", symbol: "play.fill", hex: Hex.timer, lines: [
            "A session is a row of phases: start-up, preparation, Pomodoros with pauses, cool-down.",
            "Tap a template to start it at once.",
            "Hold a template to write what you will work on, set tags and the number of Pomodoros first.",
            "The quick timer is one single Pomodoro of the minutes you pick.",
            "A start link from another app starts a session, or a line says why it did not.",
        ]),
        Part(id: "timer", title: "While it runs", symbol: "timer", hex: Hex.timer, lines: [
            "The ring and the big figure count the phase down; below is when the whole session ends.",
            "Pause, skip, go back, or add and take off a minute.",
            "Tap a phase in the list to jump to it.",
            "Interrupted counts one interruption for this session.",
            "Stop asks whether to keep the session in History or to discard it.",
        ]),
        Part(id: "change", title: "When a phase ends", symbol: "bell.fill", hex: Hex.alerts, lines: [
            "Each kind of phase has its own chime, and a voice can say the next phase.",
            "On a locked iPhone a notice rings and the countdown shows on the Lock Screen.",
            "With \"wait for a tap\" the next phase starts only when you tap Start.",
            "Not ready yet? 1 min more or 5 min more reopens the phase that just ended.",
        ]),
        Part(id: "templates", title: "Templates", symbol: "square.stack.fill", hex: Hex.templates, lines: [
            "A template is your own row of phases, each with a name and a length.",
            "Add phases one by one, or a block of Pomodoros with pauses in one go.",
            "Hold and drag templates and phases into your own order.",
            "Five templates are there from the start; you can change or remove them.",
        ]),
        Part(id: "history", title: "History and goal", symbol: "chart.bar.fill", hex: Hex.history, lines: [
            "Every session is kept with its Pomodoros, focus time, tags and your closing note.",
            "A session you left without Done is kept by itself when you open the app 10 minutes later or more.",
            "A Pomodoro counts when it rang out, or when you left it after 80 % of its time.",
            "The daily goal is a number of Pomodoros; the ring on the first screen fills up.",
            "Days in a row counts the days with at least one Pomodoro.",
        ]),
        Part(id: "storage", title: "Your data", symbol: "icloud.fill", hex: Hex.storage, lines: [
            "Templates, history and the goal are kept in iCloud and show on iPhone, iPad and Mac.",
            "A session that is running lives on the device you started it on.",
            "A safety copy is made every day you use the app; Settings can put one back.",
            "Settings brings in a backup file of the old web app, once or again, without doubles.",
        ]),
    ]

    public static let signs: [Sign] = [
        Sign(id: "startup", symbol: PhaseKind.startup.symbol, hex: PhaseKind.startup.hex, name: "Amber sunrise", meaning: "A start-up phase."),
        Sign(id: "prep", symbol: PhaseKind.prep.symbol, hex: PhaseKind.prep.hex, name: "Plum clipboard", meaning: "A preparation phase."),
        Sign(id: "focus", symbol: PhaseKind.focus.symbol, hex: PhaseKind.focus.hex, name: "Blue timer", meaning: "A Pomodoro: focus time. Only this counts as focus."),
        Sign(id: "pause", symbol: PhaseKind.pause.symbol, hex: PhaseKind.pause.hex, name: "Green cup", meaning: "A pause."),
        Sign(id: "longbreak", symbol: PhaseKind.longbreak.symbol, hex: PhaseKind.longbreak.hex, name: "Violet walker", meaning: "A long break."),
        Sign(id: "cooldown", symbol: PhaseKind.cooldown.symbol, hex: PhaseKind.cooldown.hex, name: "Indigo moon", meaning: "A cool-down phase."),
        Sign(id: "bar", symbol: "rectangle.split.3x1.fill", hex: Hex.timer, name: "Coloured strip", meaning: "A template's phases in order; each piece as wide as it is long."),
        Sign(id: "done", symbol: "checkmark", hex: Hex.storage, name: "Tick", meaning: "This phase is done."),
        Sign(id: "now", symbol: "play.fill", hex: Hex.timer, name: "Play", meaning: "Start, or the phase that is on now."),
        Sign(id: "paused", symbol: "pause.fill", hex: Hex.timer, name: "Two bars", meaning: "Pause the countdown."),
        Sign(id: "skip", symbol: "forward.end.fill", hex: Hex.timer, name: "Arrow to a bar", meaning: "Skip to the next phase."),
        Sign(id: "back", symbol: "backward.end.fill", hex: Hex.timer, name: "Arrow back to a bar", meaning: "This phase from its start; in its first 5 seconds, the phase before."),
        Sign(id: "tap", symbol: "hand.tap.fill", hex: Hex.alerts, name: "Tapping hand", meaning: "Waits for a tap: the next phase does not start by itself."),
        Sign(id: "interrupted", symbol: "hand.raised.fill", hex: Hex.alerts, name: "Raised hand", meaning: "An interruption, counted for the session."),
        Sign(id: "goal", symbol: "target", hex: Hex.goal, name: "Amber ring", meaning: "Today's Pomodoros towards your daily goal."),
        Sign(id: "streak", symbol: "flame.fill", hex: Hex.goal, name: "Flame", meaning: "Days in a row with at least one Pomodoro."),
        Sign(id: "tag", symbol: "tag.fill", hex: Hex.history, name: "Tag", meaning: "A tag on a session or template."),
        Sign(id: "note", symbol: "text.quote", hex: Hex.history, name: "Quote", meaning: "What you meant to work on, or your closing note."),
        Sign(id: "voice", symbol: "speaker.wave.2.fill", hex: Hex.alerts, name: "Speaker", meaning: "Chimes and the voice."),
        Sign(id: "cloud", symbol: "icloud.fill", hex: Hex.storage, name: "Grey cloud", meaning: "A line about iCloud and saving."),
        Sign(id: "info", symbol: "info.circle.fill", hex: Hex.storage, name: "Grey i", meaning: "A line that says what happened, or why nothing started."),
        Sign(id: "alarm", symbol: "exclamationmark.triangle.fill", hex: Hex.alarm, name: "Red triangle", meaning: "Something could not be saved or read."),
    ]
}
