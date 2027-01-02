import SwiftUI
import Combine
import AVFoundation
import AudioToolbox
import UserNotifications
import PomoCore
#if os(iOS)
import ActivityKit
import UIKit
#else
import AppKit
#endif

/// The session that is running, on THIS device: it keeps the run (`PomoCore.Run`, the rules), looks at the clock,
/// and does everything a phase change needs — the chime, the voice, the notices for a locked screen, the Lock
/// Screen card, keeping the screen awake. A finished session goes into the store's History.
///
/// How a phase change reaches him:
///  · App in front: the app plays the phase's chime itself (it respects the silent switch) and, if switched on,
///    says the next phase.
///  · App behind or the device locked: a notice, set in advance for every phase end, rings with the phase's chime
///    (it respects silent mode and Focus). While a session runs the app stays awake behind the locked screen
///    (a silent sound), so the voice still speaks and the Lock Screen card moves on; should iOS put the app to
///    sleep all the same, the notices and the card's own countdown carry on without it.
///  · After a sleep: no burst of chimes — one line says what ended while he was away.
///
/// The run is kept in this device's settings at every change, so it survives the app being closed.
/// Test and picture runs (`-demo`, `-uiTesting`) ask for no notices, start no card and make no sound.
@MainActor
final class RunCenter: NSObject, ObservableObject {
    @Published private(set) var run: Run?
    /// What ended while the app was asleep; shown once on the timer.
    @Published var notice: String?
    /// A session that just went into History: the page for the closing note opens for it.
    @Published var ended: Session?
    /// Notices are switched off for the app in the device's Settings: said in the app, never silent.
    @Published private(set) var noticesOff = false

    /// Per device.
    @Published var soundOn: Bool { didSet { defaults.set(soundOn, forKey: Key.sound) } }
    @Published var voiceOn: Bool { didSet { defaults.set(voiceOn, forKey: Key.voice); if !voiceOn { voice.stopSpeaking(at: .immediate) } } }
    @Published var keepAwake: Bool { didSet { defaults.set(keepAwake, forKey: Key.awake); applyAwake() } }

    private enum Key { static let run = "run", sound = "soundOn", voice = "voiceOn", awake = "keepAwake", last = "lastTemplate", asked = "askedForNotices" }
    private let defaults: UserDefaults
    private let isTestRun: Bool
    private weak var store: Store?
    /// PARAGON's shared folder: the time of sessions started for one of its tasks goes there.
    private let paragon: ParagonFolder
    /// A start link that came while a page with Save was open: it starts when that page closes.
    private var held: StartLink?
    /// What the page with Save says about it.
    @Published var heldNotice: HeldNotice?
    struct HeldNotice: Equatable { var title: String; var text: String }
    /// The last line about a session that kept itself.
    private var keptLine: String?
    private var sayLater: Task<Void, Never>?
    private var clock: Timer?
    private let voice = AVSpeechSynthesizer()
    private var sounds: [String: SystemSoundID] = [:]
    private var silence: AVAudioPlayer?
    private var napHold: NSObjectProtocol?

    init(store: Store) {
        self.store = store
        isTestRun = store.isTestRun
        defaults = isTestRun ? (UserDefaults(suiteName: "AMSPomoTimer-Test") ?? .standard) : .standard
        defaults.register(defaults: [Key.sound: true, Key.voice: false, Key.awake: true])
        soundOn = defaults.bool(forKey: Key.sound); voiceOn = defaults.bool(forKey: Key.voice); keepAwake = defaults.bool(forKey: Key.awake)
        paragon = ParagonFolder(defaults: defaults, isTestRun: isTestRun)
        super.init()
        if isTestRun { run = RunCenter.pictureRun(store.data) }
        else if let raw = defaults.data(forKey: Key.run), let saved = try? JSONDecoder.app.decode(Run.self, from: raw) { run = saved }
        if !isTestRun { UNUserNotificationCenter.current().delegate = self; voice.delegate = self }
        catchUp()
        refreshNotices()
    }

    /// The template started last (for the start link "last").
    var lastTemplateID: String? { defaults.string(forKey: Key.last) }

    // MARK: Starting

    /// Starts a session. `pomodoros` and `waitForTap` are the choices of the page "Before you start". False when
    /// it did not start; the line on the timer then says why.
    @discardableResult
    func start(_ template: Template, intention: String = "", tags: [String]? = nil, pomodoros: Int? = nil, waitForTap: Bool? = nil, job: Job? = nil) -> Bool {
        guard let store else { return false }
        if let run { notice = StartLink.busy(run); return false }
        var t = template
        if let pomodoros { t = t.withPomodoros(pomodoros) }
        if let waitForTap { t.autoAdvance = !waitForTap }
        var new = Run(template: t, autoAdvance: store.data.settings.autoAdvance, intention: intention, tags: tags, now: Date())
        guard new.state == .running else { notice = "The template “\(t.name)” has no phases yet."; return false }
        new.job = job
        defaults.set(template.id, forKey: Key.last)
        begin(new)
        return true
    }
    func startQuick(minutes: Int, job: Job? = nil) {
        if let run { notice = StartLink.busy(run); return }
        var new = Run.quick(minutes: minutes, now: Date())
        new.job = job
        new.intention = job?.words ?? ""
        begin(new)
    }
    private func begin(_ new: Run) {
        run = new; notice = nil
        askForNotices()
        if let step = new.step { announce(chime: step.knownKind.chime, say: "\(new.title(of: 0)), \(RunCenter.spoken(step.seconds)).") }
        changed()
    }

    /// A start link (`PomoCore.StartLink`). `pageOpen`: a page with Save is open, so the link waits for it to close
    /// and that page says so — or says at once why it cannot start. True when the timer should show.
    @discardableResult
    func open(_ url: URL, pageOpen: Bool = false) -> Bool {
        guard let link = StartLink(url), let store else { return false }
        guard pageOpen else { follow(link); return true }
        // Only the timer is asked for (a tap on the Lock Screen card): the page stays, and a link that waits, too.
        if link.what == .show { return false }
        catchUp()
        if let why = reason(link, store) {
            // Also on the timer: a question open on that page can keep this alert from showing.
            notice = withKept(why)
            say(HeldNotice(title: "Nothing was started", text: why))
            return false
        }
        let words = link.job?.words ?? ""
        var text = "A start link came in" + (words.isEmpty ? "" : " for “\(words)”") + ". It starts when you close this page."
        if held != nil { text += " It takes the place of the link before it." }
        held = link
        say(HeldNotice(title: "Not started yet", text: text))
        return false
    }
    /// An alert that is showing does not change its words: it goes first.
    private func say(_ new: HeldNotice) {
        guard heldNotice != nil else { heldNotice = new; return }
        heldNotice = nil
        sayLater?.cancel()
        sayLater = Task { try? await Task.sleep(for: .milliseconds(500)); if !Task.isCancelled { heldNotice = new } }
    }
    /// The line about a session that has just kept itself is not lost when another line comes.
    private func withKept(_ line: String) -> String { notice != nil && notice == keptLine ? "\(notice ?? "") \(line)" : line }
    /// Why this link cannot start anything now; nil when it can.
    private func reason(_ link: StartLink, _ store: Store) -> String? {
        if link.what == .show { return nil }
        if case .no(let why) = link.answer(templates: store.data.liveTemplates, last: lastTemplateID) { return why }
        if let run, run.state != .finished || store.needsUpdate { return StartLink.busy(run) }
        return nil
    }
    /// The page with Save has closed. True when a link waited for that.
    func pageClosed() -> Bool {
        sayLater?.cancel()
        heldNotice = nil
        guard let link = held else { return false }
        held = nil
        follow(link)
        return true
    }
    private func follow(_ link: StartLink) {
        guard let store else { return }
        catchUp()
        if link.what == .show { return }
        if let why = reason(link, store) { notice = withKept(why); return }
        // The line about a session that has just kept itself stays, also when the new one starts.
        var kept = notice != nil && notice == keptLine ? keptLine : nil
        // A session that ran to its end only waits for Done: it is kept, and the new one starts.
        if run?.state == .finished { kept = keepFinished() }
        if let run { notice = StartLink.busy(run); return }
        switch link.answer(templates: store.data.liveTemplates, last: lastTemplateID) {
        case .start(let t): start(t, intention: link.job?.words ?? "", job: link.job)
        case .quick(let m): startQuick(minutes: m, job: link.job)
        case .show, .no: break
        }
        if let kept { notice = kept }
    }

    // MARK: A finished session keeps itself

    /// The app was opened: a session that ended ten minutes ago or more is kept without Done, and a line says so.
    /// True when that happened (the timer, which has the line, should show).
    func opened() -> Bool {
        paragon.sayAbilities()
        paragon.handWaiting()
        guard run?.keepsItself(Date()) == true, let line = keepFinished(opening: true) else { return false }
        notice = line
        return true
    }
    /// Keeps the finished session without opening the page for the closing note. The line to show; nil when it
    /// could not be kept (then the session stays on the timer; a newer version's data has its own card).
    private func keepFinished(opening: Bool = false) -> String? {
        guard var r = run, r.state == .finished, let store, !store.needsUpdate else { return nil }
        let session = r.end(Date())
        var line = "“\(session.name)” ended without a minute of focus, so there was nothing to keep."
        if Run.worthKeeping(session) {
            guard keep(session) else { return nil }
            let end = session.endedAt
            let time = end.formatted(date: .omitted, time: .shortened)
            line = "“\(session.name)” ended \(Calendar.current.isDateInToday(end) ? "at \(time)" : "on \(end.formatted(.dateTime.weekday(.wide).day().month(.wide))) at \(time)") and was kept in History."
            if opening {
                // At opening the window never waits for PARAGON's folder: the time is stored here first, then handed over.
                if let work = WorkLine(session, job: r.job, stretches: r.stretches, device: Device.word) { paragon.handWaiting(work) }
            } else if !report(session, r) { line += " " + RunCenter.waits }
        }
        run = nil
        keptLine = line
        changed()
        return line
    }
    /// Into History. Is it there already (the app closed right after), his note, words and tags stay, or its removal.
    private func keep(_ session: Session) -> Bool {
        guard let store else { return false }
        guard let old = store.data.sessions.first(where: { $0.id == session.id }) else { return store.addSession(session) }
        if old.isRemoved || old.endedAt >= session.endedAt { return true }
        var new = session
        new.note = old.note; new.intention = old.intention; new.tags = old.tags
        return store.saveSession(new)
    }
    /// The time goes to PARAGON when the session was for one of its tasks. False when it has to wait.
    private func report(_ session: Session, _ run: Run) -> Bool {
        guard let line = WorkLine(session, job: run.job, stretches: run.stretches, device: Device.word) else { return true }
        return paragon.hand(line)
    }
    private static let waits = "Its time could not be handed to PARAGON yet; the app tries again each time it opens."

    // MARK: What he taps

    private func edit(_ body: (inout Run, Date) -> Void) {
        guard var r = run else { return }
        let now = Date()
        _ = r.tick(now)
        body(&r, now)
        run = r; notice = nil
        changed()
    }
    func pause() { edit { $0.pause($1) } }
    func resume() { edit { $0.resume($1) } }
    func adjust(by seconds: TimeInterval) { edit { $0.adjust(by: seconds, $1) } }
    func interrupted() { edit { r, _ in r.interrupted() } }
    func skip() {
        edit { $0.skip($1) }
        sayPhase()
    }
    func back() {
        edit { $0.back($1) }
        sayPhase()
    }
    func jump(to index: Int) {
        edit { $0.jump(to: index, $1) }
        sayPhase()
    }
    /// After a phase rang out: the next phase starts.
    func startNext() {
        edit { $0.startNext($1) }
        sayPhase()
    }
    /// After a phase rang out: "1 min more".
    func extend(minutes: Int) { edit { $0.extend(by: TimeInterval(minutes * 60), $1) } }

    /// Ends the session: kept in History (and the page for the closing note opens), or discarded.
    func stop(keep: Bool) {
        guard var r = run else { return }
        let session = r.end(Date())
        var handed = true
        // Under a minute of focus and not run to its end: nothing worth a line in History.
        if keep, Run.worthKeeping(session) {
            // A store that cannot save now (a newer version wrote the data) says so; the session stays on the timer.
            guard self.keep(session) else { run = r; changed(); return }
            ended = session
            handed = report(session, r)
        }
        run = nil; notice = handed ? nil : RunCenter.waits
        voice.stopSpeaking(at: .immediate)
        changed()
    }

    /// Stopping now would leave something for History (it ran to its end, or held a minute of focus).
    var worthKeeping: Bool {
        guard var r = run else { return false }
        return Run.worthKeeping(r.end(Date()))
    }

    // MARK: The clock

    /// Twice a second while a session runs.
    private func tick() {
        guard var r = run, r.state == .running else { return }
        let now = Date()
        let events = r.tick(now)
        keepAlive()
        guard !events.isEmpty else { return }
        run = r
        happened(events, now: now)
        // The notices for the coming phase ends were set when the session started and still hold: taking them
        // away here would silence the one for this very end, which iOS may not have rung yet.
        changed(resetNotices: false)
    }

    /// The app is in front again (or just started): take every phase end that passed meanwhile.
    func catchUp() {
        var fresh = false
        defer { changed(resetNotices: !fresh) }
        guard var r = run else { return }
        let now = Date()
        let events = r.tick(now)
        guard !events.isEmpty else { return }
        run = r
        if case .some(let last) = events.last {
            let at: Date
            switch last { case .started(_, let t), .rangOut(_, let t): at = t; case .finished(let t): at = t }
            fresh = now.timeIntervalSince(at) < 5
        }
        happened(events, now: now)
    }

    private func happened(_ events: [Run.Event], now: Date) {
        guard let r = run, let last = events.last else { return }
        let at: Date
        let chime: String, say: String, line: String
        switch last {
        case .started(let i, let t):
            at = t
            chime = r.steps[i].knownKind.chime
            say = "\(r.title(of: i)), \(RunCenter.spoken(r.steps[i].seconds))."
            line = "\(r.title(of: i - 1)) ended and \(r.title(of: i)) began"
        case .rangOut(let i, let t):
            at = t
            chime = (r.nextStep ?? r.steps[i]).knownKind.chime
            say = "\(r.title(of: i)) is done." + (r.nextStep == nil ? "" : " Tap to start \(r.title(of: i + 1)).")
            line = "\(r.title(of: i)) ended"
        case .finished(let t):
            at = t
            chime = "chime-done"; say = "Session done."; line = "The session ended"
        }
        let ago = now.timeIntervalSince(at)
        if ago > 8 {
            // Slept through: no chimes for what is long over, one line instead.
            notice = "While you were away: \(line) \(Span.text(Int(ago))) ago."
        } else {
            announce(chime: chime, say: say)
        }
    }

    private func sayPhase() {
        guard let r = run, r.state == .running, let step = r.step else { return }
        announce(chime: step.knownKind.chime, say: "\(r.title(of: r.index)), \(RunCenter.spoken(Int(r.remaining(Date()).rounded()))).")
    }

    /// "25 minutes", "1 minute", "45 seconds", "1 hour 5 minutes".
    static func spoken(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) seconds" }
        let m = Int((Double(seconds) / 60).rounded())
        func unit(_ n: Int, _ word: String) -> String { "\(n) \(word)\(n == 1 ? "" : "s")" }
        if m < 60 { return unit(m, "minute") }
        return unit(m / 60, "hour") + (m % 60 == 0 ? "" : " " + unit(m % 60, "minute"))
    }

    // MARK: After every change

    private func changed(resetNotices: Bool = true) {
        if isTestRun { return }
        if let run, let raw = try? JSONEncoder.app.encode(run) { defaults.set(raw, forKey: Key.run) } else { defaults.removeObject(forKey: Key.run) }
        let running = run?.state == .running
        if running, clock == nil {
            let t = Timer(timeInterval: 0.5, repeats: true) { [weak self] _ in Task { @MainActor in self?.tick() } }
            RunLoop.main.add(t, forMode: .common)
            clock = t
        } else if !running { clock?.invalidate(); clock = nil }
        setNotices(reset: resetNotices)
        applyAwake()
        keepAlive()
        syncCard()
    }

    // MARK: Chime and voice

    fileprivate var inFront: Bool {
        #if os(iOS)
        UIApplication.shared.applicationState == .active
        #else
        NSApp?.isActive ?? true
        #endif
    }

    /// The chime plays here when the app is in front (a notice rings it otherwise — or nothing would, with
    /// notices switched off, so then it plays here too). The voice speaks wherever the app is awake.
    private func announce(chime: String, say: String) {
        guard !isTestRun else { return }
        #if os(macOS)
        // A Mac app is awake wherever it is: it always plays the chime itself (its notices are silent banners).
        if soundOn { play(chime) }
        #else
        if soundOn, inFront || noticesOff { play(chime) }
        #endif
        guard voiceOn else { return }
        voice.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: say)
        u.voice = AVSpeechSynthesisVoice(language: "en-GB") ?? AVSpeechSynthesisVoice(language: "en-US")
        u.preUtteranceDelay = soundOn ? 1.6 : 0
        voice.speak(u)
    }

    /// Played as a system sound: on iPhone and iPad it respects the silent switch.
    private func play(_ name: String) {
        var id = sounds[name] ?? 0
        if id == 0, let url = Bundle.main.url(forResource: name, withExtension: "wav") {
            AudioServicesCreateSystemSoundID(url as CFURL, &id)
            sounds[name] = id
        }
        if id != 0 { AudioServicesPlaySystemSound(id) }
    }
    /// "Test the chime" in Settings.
    func testAlert() {
        play(PhaseKind.focus.chime)
        guard voiceOn else { return }
        voice.stopSpeaking(at: .immediate)
        let u = AVSpeechUtterance(string: "Pomodoro, 25 minutes.")
        u.voice = AVSpeechSynthesisVoice(language: "en-GB") ?? AVSpeechSynthesisVoice(language: "en-US")
        u.preUtteranceDelay = 1.6
        voice.speak(u)
    }

    // MARK: Notices for a locked screen

    nonisolated private static let noticeIDs = (0..<40).map { "phase-\($0)" } + ["waiting"]

    private func askForNotices() {
        guard !isTestRun else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { [weak self] _, _ in
            Task { @MainActor in self?.refreshNotices(); self?.setNotices() }
        }
    }
    func refreshNotices() {
        guard !isTestRun else { return }
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] s in
            let off = s.authorizationStatus == .denied
            Task { @MainActor in if let self, self.noticesOff != off { self.noticesOff = off } }
        }
    }

    /// One change after the other, and never on the screen's thread: taking a notice away WAITS for the system's
    /// notification service, and the app would stand still as long as that is slow.
    nonisolated private static let line = DispatchQueue(label: "com.schabbauer.AMSPomoTimer.notices", qos: .userInitiated)

    /// One notice for every phase end still to come (none while paused); set again at every change.
    private func setNotices(reset: Bool = true) {
        let center = UNUserNotificationCenter.current()
        let awake = StayAwake()
        guard let r = run else {
            RunCenter.line.async {
                defer { awake.done() }
                if reset { center.removePendingNotificationRequests(withIdentifiers: RunCenter.noticeIDs) }
                center.removeDeliveredNotifications(withIdentifiers: RunCenter.noticeIDs)
            }
            return
        }
        let now = Date()
        var wanted: [(id: String, content: UNNotificationContent, at: Date)] = []
        func add(_ id: String, _ title: String, _ body: String, chime: String, in seconds: TimeInterval) {
            let c = UNMutableNotificationContent()
            c.title = title; c.body = body
            #if os(iOS)
            c.sound = soundOn ? UNNotificationSound(named: UNNotificationSoundName(chime + ".wav")) : nil
            #endif
            wanted.append((id, c, now.addingTimeInterval(seconds)))
        }
        for (n, end) in (reset ? Array(r.comingEnds().prefix(40)) : []).enumerated() {
            let i = end.index
            let left = end.at.timeIntervalSince(now)
            if i >= r.steps.count - 1 {
                add("phase-\(n)", "Session done", "\(r.name): every phase is done.", chime: "chime-done", in: left)
            } else if r.autoAdvance {
                add("phase-\(n)", "\(r.title(of: i + 1)), \(Span.text(r.steps[i + 1].seconds))", "\(r.title(of: i)) is done.", chime: r.steps[i + 1].knownKind.chime, in: left)
            } else {
                add("phase-\(n)", "\(r.title(of: i)) is done", "Open the app to start \(r.title(of: i + 1)).", chime: r.steps[i + 1].knownKind.chime, in: left)
            }
        }
        // Waiting for his tap: one more ring after ten minutes.
        if r.state == .waiting, let since = r.idleSince, let next = r.nextStep {
            let left = since.addingTimeInterval(600).timeIntervalSince(now)
            if left > 1 { add("waiting", "Still waiting", "\(r.title(of: r.index)) is done. Open the app to start \(next.title).", chime: next.knownKind.chime, in: left) }
        }
        let requests = wanted
        RunCenter.line.async { [weak self] in
            // The app stood still in between: a phase end that passed more than 2 seconds ago gets no late notice.
            let requests = requests.filter { $0.at.timeIntervalSinceNow > -2 }
            if reset {
                // A notice that stays is only replaced (same id), never taken away first.
                let keep = Set(requests.map(\.id))
                center.removePendingNotificationRequests(withIdentifiers: RunCenter.noticeIDs.filter { !keep.contains($0) })
            }
            let all = DispatchGroup()
            for one in requests {
                all.enter()
                // Counted from the moment it is handed over, so a slow service does not make it late.
                let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, one.at.timeIntervalSinceNow), repeats: false)
                center.add(UNNotificationRequest(identifier: one.id, content: one.content, trigger: trigger)) { error in
                    defer { all.leave() }
                    // Not allowed: the first screen says that already (`noticesOff`).
                    guard let error, (error as? UNError)?.code != .notificationsNotAllowed else { return }
                    Task { @MainActor in self?.notice = "A notice for a phase change could not be set: keep the app in front to hear it." }
                }
            }
            all.notify(queue: RunCenter.line) { awake.done() }
        }
    }

    // MARK: Awake

    /// The screen stays on while a session runs (his switch), and a Mac does not nap.
    private func applyAwake() {
        let running = run?.state == .running
        #if os(iOS)
        UIApplication.shared.isIdleTimerDisabled = running && keepAwake && !isTestRun
        #else
        if running, napHold == nil {
            napHold = ProcessInfo.processInfo.beginActivity(options: [.userInitiatedAllowingIdleSystemSleep], reason: "A session is running")
        } else if !running, let hold = napHold {
            ProcessInfo.processInfo.endActivity(hold); napHold = nil
        }
        #endif
    }

    /// iPhone and iPad: a silent sound keeps the app awake behind a locked screen while a session runs.
    fileprivate func keepAlive() {
        #if os(iOS)
        guard !isTestRun else { return }
        let running = run?.state == .running
        if running {
            if silence == nil, let url = Bundle.main.url(forResource: "silence", withExtension: "wav") {
                try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
                silence = try? AVAudioPlayer(contentsOf: url)
                silence?.numberOfLoops = -1
                silence?.volume = 0
            }
            if silence?.isPlaying != true {
                try? AVAudioSession.sharedInstance().setActive(true)
                silence?.play()
            }
        } else if let player = silence, player.isPlaying, !voice.isSpeaking {
            player.stop()
            try? AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
        }
        #endif
    }

    // MARK: The Lock Screen card (iPhone and iPad)

    #if os(iOS)
    private var cardWork: Task<Void, Never>?
    private var shown: PomoCardAttributes.ContentState?

    private func cardState() -> (state: PomoCardAttributes.ContentState, stale: Date?)? {
        guard let r = run, let step = r.step else { return nil }
        let now = Date()
        func leg(_ i: Int, _ start: Date, _ end: Date) -> PomoCardAttributes.Leg { .init(title: r.title(of: i), kind: r.steps[i].kind, start: start, end: end) }
        switch r.state {
        case .running:
            var start = (r.since ?? now).addingTimeInterval(-r.spent)
            var legs: [PomoCardAttributes.Leg] = []
            for end in r.comingEnds().prefix(14) { legs.append(leg(end.index, start, end.at)); start = end.at }
            return (.init(state: "running", legs: legs, pausedLeft: nil, nextTitle: nil), legs.first?.end)
        case .paused:
            return (.init(state: "paused", legs: [leg(r.index, now, now)], pausedLeft: r.remaining(now), nextTitle: nil), nil)
        case .waiting:
            return (.init(state: "waiting", legs: [leg(r.index, now, now)], pausedLeft: nil, nextTitle: r.nextStep.map { _ in r.title(of: r.index + 1) }), nil)
        case .finished:
            _ = step
            return (.init(state: "finished", legs: [leg(r.index, now, now)], pausedLeft: nil, nextTitle: nil), nil)
        }
    }

    /// Puts the card in step with the run: one change at a time, in order.
    private func syncCard() {
        guard !isTestRun else { return }
        let want = cardState()
        let name = run?.name ?? ""
        let front = inFront
        let before = cardWork
        cardWork = Task { [weak self] in
            await before?.value
            await self?.applyCard(want, name: name, mayStart: front)
        }
    }

    private func applyCard(_ want: (state: PomoCardAttributes.ContentState, stale: Date?)?, name: String, mayStart: Bool) async {
        var live: Activity<PomoCardAttributes>?
        for card in Activity<PomoCardAttributes>.activities {
            let alive = card.activityState == .active || card.activityState == .stale
            if want != nil, live == nil, alive, card.attributes.name == name { live = card }
            else { await card.end(nil, dismissalPolicy: .immediate) }
        }
        guard let want else { shown = nil; return }
        let content = ActivityContent(state: want.state, staleDate: want.stale)
        if let live {
            if shown != want.state { await live.update(content); shown = want.state }
        } else {
            shown = nil
            // iOS starts a card only for an app that is in front.
            guard mayStart, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            if (try? Activity.request(attributes: PomoCardAttributes(name: name), content: content, pushType: nil)) != nil { shown = want.state }
        }
    }
    #else
    private func syncCard() {}
    #endif

    // MARK: Pictures and screen tests

    /// `-run running|paused|waiting|finished|left` (left = it ended long ago; `-job yes` = for a task): a session in that state, made from the first template.
    private static func pictureRun(_ data: PomoData) -> Run? {
        guard let want = LaunchArg.value("-run"), var t = data.liveTemplates.first else { return nil }
        let now = Date()
        if want == "waiting" { t.autoAdvance = false }
        var r = Run(template: t, autoAdvance: true, intention: "Plan the garden beds", tags: ["planning"],
                    now: now.addingTimeInterval(want == "left" ? -4 * 3600 : want == "finished" ? -Double(t.totalSeconds + 60) : want == "waiting" ? -150 : -683))
        _ = r.tick(now)
        if LaunchArg.value("-job") != nil { r.intention = "Book the night train"; r.job = Job(projectTitle: "Plan the Kungsleden trip", task: r.intention) }
        if want == "paused" { r.pause(now) }
        if want == "running" || want == "paused" { r.interrupted() }
        return r
    }
}

extension RunCenter: UNUserNotificationCenterDelegate {
    /// App really in front: no banner and no notice sound — the app has played the chime itself. Half in front
    /// (Control Centre pulled down, the app switcher): the notice shows and rings, because the app did not.
    /// 🚨 Keep the form WITH a completion handler, answered on the screen's thread: the `async` form may answer from
    /// another thread, and iOS stops the app for that.
    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                            withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        DispatchQueue.main.async {
            let front = MainActor.assumeIsolated { self.inFront }
            #if os(iOS)
            completionHandler(front ? [] : [.banner, .list, .sound])
            #else
            completionHandler(front ? [] : [.banner, .list])
            #endif
        }
    }
}

extension RunCenter: AVSpeechSynthesizerDelegate {
    /// The voice has finished: the silent sound that kept the app awake for it may stop now.
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) { Task { @MainActor in self.keepAlive() } }
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) { Task { @MainActor in self.keepAlive() } }
}

/// Keeps the app running after it was left, until the notices are handed over. iOS may ask for an earlier end.
@MainActor
final class StayAwake {
    #if os(iOS)
    private var id = UIBackgroundTaskIdentifier.invalid
    init() {
        id = UIApplication.shared.beginBackgroundTask(withName: "Notices") { MainActor.assumeIsolated { self.end() } }
    }
    private func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id); id = .invalid
    }
    #else
    private var activity: NSObjectProtocol?
    /// How many changes are still on their way to the system, and what waits for the last of them (Quit).
    private static var open = 0
    private static var whenEmpty: (() -> Void)?
    init() {
        activity = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Setting notices")
        StayAwake.open += 1
    }
    private func end() {
        guard let activity else { return }
        ProcessInfo.processInfo.endActivity(activity)
        self.activity = nil
        StayAwake.open -= 1
        if StayAwake.open == 0 { StayAwake.finish() }
    }
    private static func finish() { let work = whenEmpty; whenEmpty = nil; work?() }

    /// True when nothing is on its way. Otherwise `work` runs once: when all is handed over, or after 2 seconds.
    static func isEmpty(orThen work: @escaping () -> Void) -> Bool {
        guard open > 0 else { return true }
        whenEmpty = work
        let limit = Timer(timeInterval: 2, repeats: false) { _ in MainActor.assumeIsolated { finish() } }
        // While the app waits to quit, only this mode is sure to run.
        RunLoop.main.add(limit, forMode: .modalPanel)
        RunLoop.main.add(limit, forMode: .common)
        return false
    }
    #endif
    nonisolated func done() { DispatchQueue.main.async { MainActor.assumeIsolated { self.end() } } }
}

#if os(macOS)
/// Quit right after Start, Pause or Stop: the app first hands its notices over (at most 2 seconds), so none is lost and
/// none comes for a session that was stopped.
@MainActor
final class QuitDelegate: NSObject, NSApplicationDelegate {
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        StayAwake.isEmpty(orThen: { sender.reply(toApplicationShouldTerminate: true) }) ? .terminateNow : .terminateLater
    }
}
#endif
