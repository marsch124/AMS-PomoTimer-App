# AMS PomoTimer — specification

Version 0.3.5 (build 9), 2 Jan 2027. The successor of the web app AMS PomoTimer 1.10.1 (which stays as it is).

## 1. What it is
A Pomodoro timer on iPhone, iPad and Mac. A **template** is a row of **phases**; starting a template runs its
phases one after the other. Every finished session goes into **History**.

## 2. Phases
| Kind | Colour | Symbol | Usual length | Counts as focus |
|---|---|---|---|---|
| Start-up | amber D98A00 | sunrise.fill | 2 min | no |
| Preparation | plum C2388F | list.clipboard.fill | 3 min | no |
| Pomodoro | blue 2563EB | timer | 25 min | yes |
| Pause | green 1F9D55 | cup.and.saucer.fill | 5 min | no |
| Long break | violet 8B6FE8 | figure.walk | 15 min | no |
| Cool-down | indigo 4338CA | moon.fill | 5 min | no |

A phase has a kind, an optional own name and a length (5 s – 6 h; the editor offers 1–360 min). No teal anywhere;
red only for alarms and Remove.

## 3. Templates
- Five built-in templates with fixed ids (`builtin_classic`, `builtin_four`, `builtin_deep`, `builtin_burst`,
  `builtin_single`), so two devices never make them twice. An unchanged built-in carries the stamp "untouched" and
  loses against any change. "Restore built-in templates" puts all five back as shipped; own templates stay.
- A template has a name, a symbol (15 to pick from, none of them a phase's symbol), a colour (8, no teal, no red),
  its phases, tags, an order, and "Next phase": as in Settings / starts by itself / waits for a tap.
- Templates screen: drag to reorder, tap to change (Cancel + Save), Duplicate, Remove (asks first).
- Editor: add a phase of any kind, add a block of n Pomodoros with pauses between, reorder by drag, remove a phase.
  Save without a name or without phases says what is missing.

## 4. Starting
- Tap a template on the Timer tab: it starts at once.
- Hold it (or its menu): "Before you start" — what you will work on, tags, the number of Pomodoros (the block
  between the first and the last Pomodoro is repeated or cut; start-up and cool-down stay), wait for a tap or not.
  This changes only this session, never the template.
- Quick timer: one Pomodoro of 5/10/15/25/45/60 or any 1–180 min (a link may ask for up to 360).
- Links: `amspomotimer://start?template=<name>`, `amspomotimer://quick?min=25`, `amspomotimer://last`,
  `amspomotimer://timer`. A link never replaces a session that is on. All rules: section 13.

## 5. The run
- States: running, paused, waiting (a phase ended and the next waits for a tap), finished.
- Running: Pause/Resume, −1 min / +1 min (never under 1 s left), Back (to the start of this phase; within its first
  5 s to the phase before), Skip, tap a phase to jump, Interrupted (a counter), Stop.
- Waiting and finished: "1 min more" / "5 min more" reopen the phase that just ended.
- A phase counts as done — and a Pomodoro as one Pomodoro — when at least 80 % of its planned length was really
  spent in it (skipping early or cutting it down with "−1 min" does not count it). Skipping the last phase before
  that ends the session as "stopped early".
  Focus time counts only seconds spent in Pomodoro phases, pauses excluded.
- The clock is the truth: the app works out where the session is from the time, so it is right after sleep, a
  locked phone or a closed window. If the app was not running when the session ended, the session ends at its
  planned end. A run that is on is kept on the device and picked up after a restart.
- Stop asks: keep in History or discard. Keep is offered only when there is something to keep: the session ran
  to its end, or holds at least a minute of focus.
- When a session is kept, a page opens for a closing note and tags ("Later" or "Save").

## 6. Chimes, voice, locked devices
- In front: a chime for the phase that begins (the web app's notes) and, if on, a voice saying its name.
  The chime respects the iPhone's silent switch; the voice does not.
- Behind or locked (iPhone, iPad): a notice with the phase's chime for every coming phase end, set when the session
  starts and set again after every change. Respects silent mode and Focus. If notices are off for the app, the
  Timer and Settings say so in an alarm line.
- Live Activity: Lock Screen and Dynamic Island show the phase, its countdown and what comes next; the app, kept
  awake by the silent sound, moves the card on at each change; should iOS put the app to sleep all the same, the
  card moves on one phase by itself and then waits for the app. Paused and waiting show as words.
- A silent sound keeps the app awake while a session runs so the voice can speak when locked (iPhone, iPad).
- Mac: the app always plays the chime itself (it is awake wherever it is); its notices are silent banners.
  A menu bar item with the time left while a session is on (Pause/Resume, Skip, Start next, Open); gone when
  no session runs. The Mac does not nap the app while a session runs.
- "Keep the screen on" (iPhone, iPad), Chimes and Voice are per device.

## 7. History
- Figures for today, this week (from Monday), all time: Pomodoros, focus time, sessions.
- Days in a row (a day counts with ≥ 1 Pomodoro; today not yet done does not break it) and the longest row.
- Charts: focus minutes of the last 28 days, focus by hour of day (a session's focus is spread evenly over the hours it ran through), focus per tag this week.
- Sessions newest first by day; tap one: figures, closing note, what it was for, tags; Remove session (asks).
- Daily goal 0–16 Pomodoros (0 = no goal); the goal card on the Timer tab shows done of goal and the row of days.

## 8. Data
- One file `pomo.json` in iCloud Drive (container `iCloud.com.schabbauer.AMSPomoTimer`), format 1.
- Every template, session and the settings record carry a stamp; on reading, the newer record wins, a removed one
  stays removed. Records a newer version wrote and this one cannot read are carried along untouched.
- Each device also keeps its own copy and daily safety copies (Settings › Safety copies: make one, put one back).
- A file from a newer format is not written over: the app says it needs an update.
- A change that could not be kept shows "Not saved" and the page stays open.
- Bring in from the web app: Settings › choose the web app's backup file (its Settings › Export), or a file laid
  into the app's iCloud folder "Bring in" (the app makes the folder; read at start, then moved to "Bring in/Done"). Templates and
  sessions get the ids `web_<id>`, so bringing the same file in twice adds nothing. Built-in web templates are not
  brought in. The daily goal is taken only if none was set here. Web symbols and colours are mapped to the app's.

## 9. Left out on purpose in 0.1
German, QR sharing of templates, text-size setting, tick sounds, alert levels, "still there?" after 45 idle minutes.

## 10. Signs
See "Signs in this app" in How it works (`Core/Sources/PomoCore/Guide.swift`); the test `GuideTests` keeps the
list complete. One mark means one thing: the tick = done, hand.tap = waits for a tap, hand.raised = interruption,
flame = days in a row, text.quote = a note, tag = a tag, play = start / on now.

## 11. Tests
- `Core/Tests`: RunTests (the timer rules), DataTests (merge, built-ins, bring-in, figures), GuideTests.
- `UITests/PomoUITests`: a quick timer for real (count, pause, +1, stop), a session for a task that is kept, start links at a cold start, a template start and skip,
  the three other tabs.

## 12. Notices made safe (0.1.1)
- `RunCenter.setNotices`: removing and adding notices runs on one serial background queue, never on the main thread, in the order of the changes. Ids no longer wanted are removed; wanted ones are added under the same id, which replaces. The time left is counted at the moment a notice is handed over; a phase end that passed more than 2 seconds before is left out and its old notice removed. `StayAwake` holds a background task (iPhone, iPad) or an activity (Mac) until the notices are handed over. Quit on the Mac waits for that too, at most 2 seconds (`QuitDelegate`).
- A notice the system does not take is said in the line on the timer; "not allowed" keeps its own card.
- `willPresent` has the completion-handler form, answered on the main thread. A tap on a notice only opens the app, as before.

## 13. Sound start links (0.3, "T1" of the plan from idea to project)
- Read by `StartLink` (Core). Every link gets an answer: a session starts, the timer shows, or a line says why not.
- `start?template=<name>`: that template (case and extra spaces ignored). No `template`: the one used last; is it gone, the first one; is there none, one Pomodoro of 25 minutes. The same for `last`. For a link with a task only templates with a Pomodoro count, because only that time is focus time. `quick?min=` 1–360, 25 when missing.
- Not started, with a line on the Timer tab: a session is on (running, paused, waiting for a tap: each in its own words), the template is not there, it has no phases, it has no Pomodoro and the link carries a task, the link's word is unknown, `min` is not a number.
- A page with Save is open: an alert on that page says that the link starts when the page closes; closing it (Save, Cancel, Later) starts it. A link that cannot start says why there at once (and on the Timer tab) and does not wait. `timer` (also a tap on the Lock Screen card) leaves the page and a waiting link alone. Only the newest link waits; the alert says when it takes the place of another. It is not kept when the app is quit.
- The last session has ended and waits for Done: it is kept in History and the new one starts; a line says so.
- **A finished session keeps itself:** when the app is opened (start, or to the front) and the session ended 10 minutes ago or more. The Timer tab shows with a line that says when it ended (with the day when that was not today) and that it was kept; the closing note can be written in History. Within the 10 minutes it stays, for "1 min more" and the closing note. Without a minute of focus and not run to its end, it goes and the line says so. If it cannot be kept, it stays on the timer. While a newer version's data blocks saving, it is not tried. A session that is in History already keeps its note, words and tags (and stays removed when it was).
- A session's id is made from its run's id, so a run kept twice is one record.
- Mac: a link uses the open window (`handlesExternalEvents`); there is one window. "Open AMS PomoTimer" in the menu bar makes it again when it was closed; a session kept from the menu bar with the window closed shows its closing-note page when the window is back.

## 14. A session knows its task (0.3, "T2")
- `start` and `quick` take, all optional: `task` (the words, one line, 300 letters at most), `taskID` (PARAGON's mark, `t` + 4–12 hex), `project` (`p-` + 12 hex), `title` (the project's name). A mark that does not fit is left out. Without task, taskID or project the session has no task.
- The task's words (else the project's name) are the session's "what you will work on"; the timer shows the project under it. `Run.job` holds all four; a run saved by an older version reads without it. `pomo.json` is unchanged (format 1).
- **The time for PARAGON:** when a session with a task is kept (Stop and keep, Done, or by itself) and holds a minute of focus, the device where that happened writes one line to `worked/pomotimer.jsonl` in PARAGON's app group: `{key, project, projectTitle, task, taskID, end, focusMinutes, device, runs}`; missing ones are left out. `key` = the session's id, `end` = ISO 8601 in UTC without parts of a second, `focusMinutes` rounded. The same key is never written twice. Lines older than 60 days go; lines this version cannot read stay. Discarded: no line.
- **`runs` (0.3.1):** `[{"start","end"}]`, ISO 8601 in UTC, oldest first: every stretch in which the clock ran in a Pomodoro phase. A pause, a break, a phase left waiting, a skip and "Back" end a stretch; "1 min more" begins a new one. `Run.stretches` collects them; a run begun by an older version has none and the field is left out. They go out in **whole minutes that add up to `focusMinutes`**: each starts on its own minute or where the one before it in the same session stopped, and the lengths are rounded along the sum, so a pause of ten seconds or many short stretches lose nothing; one that comes to no minute is left out. The whole field is also left out when the stretches do not fit the session (the device's clock was set back). PARAGON 429 writes one line per stretch (two when it passes midnight), and without `runs` one line of `focusMinutes` that ends at `end`.
- **Skip in the last phase, then "1 min more" (0.3.1):** the clock goes on from what really ran; the skipped part is not counted, and the session stays "ended early" until 80 % of the phase has run.
- The file is written whole in one step. PARAGON only reads it and remembers the keys it took. A line that cannot be written waits in this device's settings, the app says so, and it is tried again each time the app opens.
- `abilities/pomotimer.json` in the same folder says `{"build": 5, "can": ["taskStart", "report"]}`, written at each opening when it changed.
- Changing or removing the session in History later does not change the line.
- Not in this version: a way back to PARAGON after the session.

## 15. Text boxes that are seen (0.3.2)
Every typed field wears one box (`App/Sources/SeenBox.swift`): padding 8 × 5 points, corner 7, white by day and white at 10 % by night, an edge of the text colour at 28 % by day and 38 % by night. Same on iPhone, iPad and Mac: template name, phase name, phase minutes, closing note, "What you meant to work on", and "What will you work on?" on the start sheet.
From 0.3.3 the box's edge belongs to the field (a tap there starts typing), and the minutes box is 52 points wide, set outside the box.

## Tags in a list with a search (0.3.4)
- `App/Sources/SearchPick.swift` is the shared list, copied unchanged from AMS-Claude-Rules: popover on Mac and iPad, sheet on iPhone.
- Before you start, template editor and session page: the tags switched on stand as chips (tap = off, `tag-<name>`); "Choose tags…" (`tag-pick`) opens the list, several ticks, Done closes.
- Offered in this order (`Tags.choices`): the eight suggested, then used tags by how often, then any on the page; no cap any more (before: 24). "Add" takes a new one, cleaned as before (lower case, 20 letters).
- Six at most: with six on, the page says "Six tags at most: switch one off first." beside the button (`tag-full`); the list says it in the empty search box and where nothing matches, and has no Add line. A typed tag that was not added is dropped at Done.
- While the list is open, Cancel and Save of the page wait.
- The symbol grid of a template stays: fifteen signs picked by sight, they have no names to search.
- Tests: `Tests/SearchPickTests.swift` (no app needed), `TagChoicesTests` in Core, screen test `testFindingATag`.

## 0.3.5 (build 9), 2 Jan 2027: repairs

- Found by reading the code, never seen happening. `Store.load()`, no file found, this device holds records, 45 seconds without iCloud's list: the store goes on, but the first write waits (`startedEmpty`) until iCloud has listed its folder or the file turns up. The device's own copy is written as always; it looks again every 20 seconds. "No file" counts only 30 seconds after iCloud's first empty answer, because a new device's first list is often empty; a file that iCloud lists but has not brought yet holds the write too. "Start without waiting" goes the same way.
- At opening, `ParagonFolder.sayAbilities()` and `handWaiting()` work away from the main thread, one writer at a time; only lines that were written stop waiting. The end of a session still hands over at once, so its page can say when the time has to wait.
