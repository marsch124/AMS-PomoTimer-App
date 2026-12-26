import SwiftUI
import Combine
import PomoCore

@main
struct PomoApp: App {
    #if os(macOS)
    @NSApplicationDelegateAdaptor(QuitDelegate.self) private var quit
    #endif
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model.store).environmentObject(model.nav).environmentObject(model.center)
                .modifier(TestLook())
                #if os(macOS)
                .frame(minWidth: 420, minHeight: 560)
                #endif
        }
        #if os(macOS)
        .defaultSize(width: 760, height: 780)
        // One window: the app keeps one place (which tab, which page with Save is open) for itself, so a
        // second window would only mirror the first — and an alert could show in the wrong one.
        .commands { CommandGroup(replacing: .newItem) { } }
        #endif

        #if os(macOS)
        // The Mac's menu bar: the phase and the time left, only while a session is on.
        MenuBarExtra(isInserted: Binding(get: { model.bar.showing }, set: { _ in })) {
            BarMenu().environmentObject(model.center)
        } label: {
            // 🚨 Only plain text and a fixed symbol here, read from a small object that changes once a second.
            // Never a TimelineView or a drawn picture: the label would ask for itself again without end.
            Label(model.bar.text, systemImage: "timer").labelStyle(.titleAndIcon)
        }
        #endif
    }
}

/// The three things every screen shares, made once and in this order (the run centre needs the store).
@MainActor
final class AppModel: ObservableObject {
    let store: Store
    let nav = Nav()
    let center: RunCenter
    #if os(macOS)
    let bar: BarTitle
    private var follow: AnyCancellable?
    #endif
    init() {
        store = Store()
        center = RunCenter(store: store)
        #if os(macOS)
        bar = BarTitle(center)
        // The scene's menu bar item reads `bar`: hand its changes on.
        follow = bar.objectWillChange.sink { [weak self] in self?.objectWillChange.send() }
        #endif
    }
}

#if os(macOS)
/// The words in the Mac's menu bar ("18:42"), worked out once a second and published only when they change.
@MainActor
final class BarTitle: ObservableObject {
    @Published private(set) var text = ""
    @Published private(set) var showing = false
    private weak var center: RunCenter?
    private var timer: Timer?
    private var watch: AnyCancellable?

    init(_ center: RunCenter) {
        self.center = center
        watch = center.$run.sink { [weak self] run in Task { @MainActor in self?.refresh(run) } }
        let t = Timer(timeInterval: 1, repeats: true) { [weak self] _ in Task { @MainActor in self?.refresh(self?.center?.run) } }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func refresh(_ run: Run?) {
        let on = run != nil && !Store.isDemo && !Store.isUITesting
        if showing != on { showing = on }
        guard let run, on else { if !text.isEmpty { text = "" }; return }
        let now = Date()
        let new: String
        switch run.state {
        case .running: new = Span.clock(run.remaining(now))
        case .paused: new = "Paused " + Span.clock(run.remaining(now))
        case .waiting: new = "Tap to go on"
        case .finished: new = "Done"
        }
        if text != new { text = new }
    }
}

/// What opens under the menu bar item.
private struct BarMenu: View {
    @EnvironmentObject private var center: RunCenter
    var body: some View {
        if let run = center.run {
            Text(run.state == .finished ? "\(run.name): done" : "\(run.title(of: run.index)) · \(run.name)")
            Divider()
            switch run.state {
            case .running:
                Button("Pause") { center.pause() }
                Button("Skip to the next phase") { center.skip() }
            case .paused:
                Button("Resume") { center.resume() }
            case .waiting:
                if run.nextStep != nil { Button("Start \(run.title(of: run.index + 1))") { center.startNext() } }
                Button("1 min more") { center.extend(minutes: 1) }
            case .finished:
                Button("Keep in History") { center.stop(keep: true); showWindow() }
            }
            Divider()
        }
        Button("Open AMS PomoTimer") { showWindow() }
    }
    private func showWindow() {
        NSApp.activate(ignoringOtherApps: true)
        for w in NSApp.windows where w.canBecomeMain { w.makeKeyAndOrderFront(nil) }
    }
}
#endif

/// `-look dark` / `-look light` force the look for pictures (simulators turn dark by themselves after sunset).
struct TestLook: ViewModifier {
    private static let forced: ColorScheme? = {
        let v = LaunchArg.value("-look")
        return v == "dark" ? .dark : v == "light" ? .light : nil
    }()
    func body(content: Content) -> some View { content.preferredColorScheme(TestLook.forced) }
}

/// "Not saved": a change that could not be kept. On the main window and on every page with Save — an alert on
/// the window behind never shows over an open sheet, so each sheet carries its own.
private struct NotSavedAlert: ViewModifier {
    let onSheet: Bool
    @EnvironmentObject private var store: Store
    func body(content: Content) -> some View {
        content.alert("Not saved", isPresented: Binding(get: { store.notSaved != nil && store.sheetsOpen == (onSheet ? 1 : 0) },
                                                         set: { if !$0 { store.notSaved = nil } })) {
            Button("OK", role: .cancel) {}
        } message: { Text(store.notSaved ?? "") }
        .onAppear { if onSheet { store.sheetsOpen += 1 } }
        .onDisappear { if onSheet { store.sheetsOpen = max(0, store.sheetsOpen - 1) } }
    }
}
extension View {
    func notSavedAlert(onSheet: Bool = true) -> some View { modifier(NotSavedAlert(onSheet: onSheet)) }
}

/// The value of a launch argument, written `-open history` (simulators) or `-open:history` (the Mac).
/// On the Mac a bare word after an argument is taken for a file to open, and the app then shows no window
/// at all — so Mac pictures use the joined form.
enum LaunchArg {
    static func value(_ name: String) -> String? {
        let a = ProcessInfo.processInfo.arguments
        if let joined = a.first(where: { $0.hasPrefix(name + ":") }) { return String(joined.dropFirst(name.count + 1)) }
        guard let i = a.firstIndex(of: name), i + 1 < a.count else { return nil }
        return a[i + 1]
    }
}

/// The four parts of the app.
enum AppTab: String, Hashable { case timer, templates, history, settings }

/// The pages behind Settings.
enum Route: Hashable { case guide, whatsNew, copies }

/// Every page with Cancel and Save (or Done). One at a time, over whatever tab is showing.
enum Sheet: Identifiable, Equatable {
    /// "Before you start": what he will work on, tags, the number of Pomodoros, wait for a tap.
    case start(String)
    case newTemplate
    case editTemplate(String)
    /// A session of History: closing note, tags. `justEnded`: opened by itself when the session ended.
    case session(String, justEnded: Bool)
    var id: String { "\(self)" }
}

/// Where the app is: the tab, the pages behind Settings, and the page with Save that is open.
@MainActor
final class Nav: ObservableObject {
    @Published var tab: AppTab = .timer
    @Published var settingsPath: [Route] = []
    @Published var sheet: Sheet?
}

struct RootView: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var center: RunCenter
    @Environment(\.scenePhase) private var phase
    @State private var opened = false

    var body: some View {
        TabView(selection: $nav.tab) {
            Tab("Timer", systemImage: "timer", value: AppTab.timer) {
                NavigationStack { TimerTab() }.tint(Theme.timer)
            }
            Tab("Templates", systemImage: "square.stack.fill", value: AppTab.templates) {
                NavigationStack { TemplatesScreen() }.tint(Theme.templates)
            }
            Tab("History", systemImage: "chart.bar.fill", value: AppTab.history) {
                NavigationStack { HistoryScreen() }.tint(Theme.history)
            }
            Tab("Settings", systemImage: "gearshape.fill", value: AppTab.settings) {
                NavigationStack(path: $nav.settingsPath) {
                    SettingsScreen()
                        .navigationDestination(for: Route.self) { route in
                            switch route {
                            case .guide: GuideView()
                            case .whatsNew: WhatsNewView()
                            case .copies: SafetyCopiesScreen()
                            }
                        }
                }
                .tint(Theme.storage)
            }
        }
        .tint(Theme.timer)
        .notSavedAlert(onSheet: false)
        .sheet(item: $nav.sheet) { sheet in
            Group {
                switch sheet {
                case .start(let id): StartSheet(templateID: id)
                case .newTemplate: TemplateSheet(templateID: nil)
                case .editTemplate(let id): TemplateSheet(templateID: id)
                case .session(let id, let justEnded): SessionSheet(sessionID: id, justEnded: justEnded)
                }
            }
            .environmentObject(store).environmentObject(nav).environmentObject(center)
            .modifier(TestLook())
        }
        .onAppear { store.firstScreenShown(); openForPictures() }
        .onChange(of: phase) { _, new in
            if new == .active { store.cameToFront(); center.catchUp(); center.refreshNotices() }
            else {
                store.flush()
                if new == .background { store.wentToBack() }
            }
        }
        // A session went into History: the page for the closing note opens (unless another page with Save is open).
        .onChange(of: center.ended) { _, session in
            guard let session else { return }
            center.ended = nil
            if nav.sheet == nil { nav.sheet = .session(session.id, justEnded: true) }
        }
        // Start links and a tap on the Lock Screen card: the timer shows.
        .onOpenURL { url in
            guard nav.sheet == nil, center.open(url) else { return }
            nav.tab = .timer
        }
    }

    /// `-open templates|history|settings|guide|whatsnew|copies` opens on that page and
    /// `-sheet start|template|newtemplate|session|ended` opens that page with Save (pictures and screen tests).
    private func openForPictures() {
        guard !opened else { return }
        opened = true
        guard store.isTestRun else { return }
        switch LaunchArg.value("-open") {
        case "templates": nav.tab = .templates
        case "history": nav.tab = .history
        case "settings": nav.tab = .settings
        case "guide": nav.tab = .settings; nav.settingsPath = [.guide]
        case "whatsnew": nav.tab = .settings; nav.settingsPath = [.whatsNew]
        case "copies": nav.tab = .settings; nav.settingsPath = [.copies]
        default: break
        }
        let templates = store.data.liveTemplates
        switch LaunchArg.value("-sheet") {
        case "start": if let t = templates.first { nav.sheet = .start(t.id) }
        case "template": if let t = templates.last { nav.sheet = .editTemplate(t.id) }
        case "newtemplate": nav.sheet = .newTemplate
        case "session": if let s = store.data.liveSessions.first { nav.sheet = .session(s.id, justEnded: false) }
        case "ended": if let s = store.data.liveSessions.first { nav.sheet = .session(s.id, justEnded: true) }
        default: break
        }
    }
}

/// The Timer tab: the start screen, or — while a session is on — the timer.
struct TimerTab: View {
    @EnvironmentObject private var center: RunCenter
    var body: some View {
        if center.run != nil { TimerScreen() } else { HomeScreen() }
    }
}
