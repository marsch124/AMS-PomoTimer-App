import Foundation

// "What's new": every version, newest first, in plain words. A test checks the newest entry names the app's version.

public struct ChangeEntry: Sendable, Equatable, Identifiable {
    public let version: String
    public let date: String
    public let new: [String]
    public let changed: [String]
    public let fixed: [String]
    public var id: String { version }
}

public enum ChangeLog {
    public static let entries: [ChangeEntry] = [
        ChangeEntry(version: "0.3.5", date: "2 Jan 2027", new: [], changed: [], fixed: [
            "On a new device with a slow start of iCloud, the app now waits for iCloud's answer before it saves there. Before: after 45 seconds it could make a second data file beside the real one, and what stood in it could be missed. Your change is always kept on the device itself meanwhile.",
            "The window no longer waits for PARAGON's shared folder when the app opens.",
        ]),
        ChangeEntry(version: "0.3.4", date: "1 Jan 2027", new: [
            "Choose tags opens a list of all your tags with a search on top, ready to type in. Tick up to six; type a new one and tap Add. It is on Before you start, in a template and on a session.",
        ], changed: [
            "Only the tags you switched on now stand on the page; tap one to switch it off. Before: a wall of up to 24 tags and a box for a new one. The list also has the tags past the first 24.",
        ], fixed: []),
        ChangeEntry(version: "0.3.3", date: "1 Jan 2027", new: [], changed: [
            "A click or tap on the edge of a text box starts typing too.",
        ], fixed: [
            "Missed in 0.3.2: in a template, the box for a phase's minutes was too narrow inside and cut the number (25). Now the whole number is seen.",
        ]),
        ChangeEntry(version: "0.3.2", date: "31 Dec 2026", new: [], changed: [
            "Every box you type in can be seen, by day and by night: a light field with a clear edge.",
        ], fixed: [
            "On the Mac the boxes for a template's name, a phase's name and minutes, a new tag, what you meant to work on and the closing note had the same colour as the card, so you could not see where to type.",
        ]),
        ChangeEntry(version: "0.3.1", date: "31 Dec 2026", new: [
            "A session for a PARAGON task now tells PARAGON the real hours you worked: one line for each stretch of focus, in whole minutes, without pauses and breaks. Before, it told only when you stopped and how many minutes, so after a long pause the time stood at the wrong hours in PARAGON, or in the next day's note.",
            "PARAGON 429 or newer has Start a Pomodoro in a task's menu. It opens this app with the task, and the time comes back under Worked.",
        ], changed: [
            "A session you began before this update is still told the old way, with the moment you stopped and the minutes.",
        ], fixed: [
            "Skip in the last phase and then 1 min more: the whole phase was counted as focus time, also the part you had skipped. Now only the time that really ran counts, and the session is still shown as ended early.",
            "If PARAGON's own clock ran on the same project during your pause, minutes of the Pomodoro could go missing in PARAGON, or count twice. With the real hours only a minute at the edge can still differ, where both clocks touch the same minute.",
        ]),
        ChangeEntry(version: "0.3", date: "31 Dec 2026", new: [
            "A session can be for a task of PARAGON: a start link may carry the task and its project. The timer shows both, and the task goes into History as what you worked on.",
            "When you keep such a session, its focus time is laid ready for PARAGON on this device. A coming PARAGON version reads it and offers the button to start; until then only the preparation is done.",
            "A session that ended and was left without Done is kept in History by itself when you open the app 10 minutes later or more, and a line says so. Before, it waited for Done until you came back to it, and no new one could start.",
            "A start link without a template name starts the template you used last.",
        ], changed: [
            "A start link that comes while a session is on: a line says which session is on and that nothing new was started. Before: nothing told you.",
            "A start link that comes while a page with Save is open: the page says so, and the session starts when you close the page. If it cannot start, the page says why. Before: the link was lost without a word.",
            "A start link that comes when the last session has ended and only waits for Done: that session is kept in History, and the new one starts.",
            "A line about your session, or about what came in from the web app, now has a grey i. Before it had the cloud, which is for iCloud and saving.",
        ], fixed: [
            "Mac: a start link could open a second window. Now it uses the one that is open.",
            "Mac: Open AMS PomoTimer in the menu bar did nothing when the window was closed. Now the window comes back.",
            "A session kept twice, because the app closed in the middle of it, is one line in History, not two.",
            "A start link with a word the app does not know, a number of minutes that is no number, or a template without phases says so.",
        ]),
        ChangeEntry(version: "0.1.1", date: "26 Dec 2026", new: [], changed: [], fixed: [
            "Notices: one that came while the app was open could stop the app. Now it cannot.",
            "Notices: the app set its notices again at the start and at every tap on Pause, Skip or plus and minus a minute, and stood still while the device was slow to answer. Now the screen never waits for that.",
            "Notices: at every change all of them were taken away and then set again. Now only those no longer needed go; the others are replaced in one go, so none is lost.",
            "Notices: if the device does not take one, a line on the timer says so. Before: nothing told you.",
            "Notices: leaving the app, or quitting it on the Mac, right after a tap could cut the setting of notices short. Now the app finishes it first.",
        ]),
        ChangeEntry(version: "0.1", date: "26 Dec 2026", new: [
            "The first version as a real app for iPhone, iPad and Mac. It takes over from the web app, which stays as it is.",
            "A session is a row of phases: start-up, preparation, Pomodoros with pauses, a long break, cool-down. Each kind has its own colour, symbol and chime.",
            "Templates: five are there from the start (Classic Pomodoro, Four Pomodoros, Deep Work 50/10, Short Burst, Single Pomodoro). Make your own, give each phase a name and a length, add a block of Pomodoros with pauses in one go, drag them into your order.",
            "Tap a template to start at once. Hold it to write what you will work on, set tags, the number of Pomodoros and whether the next phase waits for a tap.",
            "Quick timer: one single Pomodoro of 5, 10, 15, 25, 45 or 60 minutes, or any number.",
            "The timer screen: a ring and a big countdown in the phase's colour, when the session ends, the list of phases to jump around in, pause, skip, back, plus and minus a minute, and a count of interruptions.",
            "New against the web app: a phase change rings on a locked iPhone, and the countdown shows on the Lock Screen and in the Dynamic Island.",
            "New against the web app: on the Mac the phase and the time left also sit in the menu bar while a session runs.",
            "A voice can say the next phase at every change.",
            "The next phase starts by itself, or waits for a tap — for all templates or for one. When a phase rang out, 1 min more or 5 min more reopens it.",
            "When a session ends you can write a closing note. History keeps every session with its Pomodoros, focus time, tags, interruptions and note, and shows today, this week, all time, the last four weeks, the hours of the day and focus per tag.",
            "Daily goal: a number of Pomodoros a day, with a ring on the first screen and the days in a row.",
            "Your data is kept in iCloud and shows on your iPhone, iPad and Mac. A safety copy is made every day you use the app.",
            "Settings brings in a backup file of the web app: your own templates, the whole history and the daily goal. Bringing the same file in again adds nothing twice.",
            "Start links for Shortcuts and Deck Mate: amspomotimer://start?template=Name, amspomotimer://quick?min=25 and amspomotimer://last.",
            "Settings has How it works, with Signs in this app, and What's new.",
        ], changed: [
            "Against the web app: the Pomodoro phase is blue instead of red-pink, because red is kept for alarms. The other phases have new colours too, none of them teal.",
            "Against the web app: the icons inside the app are Apple's own symbols.",
            "Left out on purpose: German, sharing a template as a QR code, and the text-size setting (the app follows the text size set on the device).",
        ], fixed: []),
    ]
    public static var newest: ChangeEntry { entries[0] }
}
