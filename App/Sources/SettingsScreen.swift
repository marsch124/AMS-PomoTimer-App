import SwiftUI
import UniformTypeIdentifiers
import PomoCore

/// One row that opens a page.
private struct SettingsRow: View {
    var symbol: String
    var title: String
    var sub: String
    var id: String
    var action: () -> Void
    var body: some View {
        Button(action: action) {
            Card {
                HStack(spacing: 8) {
                    IconBadge(symbol: symbol, colour: Theme.storage, size: 34)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(title).font(.body.weight(.semibold)).foregroundStyle(.primary)
                        Text(sub).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                }
            }
            .contentShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(id)
    }
}

/// One part of Settings: its symbol and name in its colour, and what can be set below.
private struct SettingsCard<Content: View>: View {
    var symbol: String
    var title: String
    var colour: Color
    @ViewBuilder var content: Content
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.gap) {
                HStack(spacing: 8) {
                    IconBadge(symbol: symbol, colour: colour, size: 34)
                    PartHeading(text: title, colour: colour)
                }
                content
            }
        }
        .tint(colour)
    }
}

/// Settings: the daily goal, how the next phase starts, chimes and voice, iCloud and safety copies, the web app's
/// backup, How it works, What's new, the version.
struct SettingsScreen: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var center: RunCenter
    @State private var picking = false
    @State private var brought: Brought?

    /// What came of bringing in a file.
    private struct Brought { var words: String; var failed = false }

    var body: some View {
        Page {
            notices
            goal
            nextPhase
            chimes
            cloud
            SettingsRow(symbol: "lifepreserver.fill", title: "Safety copies (\(store.safetyCopies.count))",
                        sub: "One a day; put one back when something went wrong", id: "settings-copies") { nav.settingsPath.append(.copies) }
            webApp
            SettingsRow(symbol: "book.fill", title: "How it works", sub: "The app in a minute, and Signs in this app", id: "settings-guide") { nav.settingsPath.append(.guide) }
            SettingsRow(symbol: "sparkles", title: "What's new", sub: "Every version, newest first", id: "settings-whatsnew") { nav.settingsPath.append(.whatsNew) }
            Text("AMS PomoTimer \(AppVersion.text)").font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .center).padding(.top, 6)
                .accessibilityIdentifier("settings-version")
        }
        .navigationTitle("Settings")
        .inlineTitle()
        .screenID("settings")
        .onAppear { center.refreshNotices() }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.json]) { bringIn($0) }
    }

    // MARK: The parts

    @ViewBuilder private var notices: some View {
        if let line = store.localProblem { NoticeCard(text: line, alarm: true, id: "notice-local") }
        if let line = store.saveProblem { NoticeCard(text: "Not sent to iCloud yet: \(line) It is saved on this \(Device.word).", alarm: true, id: "notice-save") }
        if let line = store.storageNotice { NoticeCard(text: line, alarm: store.fileState == .damaged, id: "notice-storage") }
    }

    /// Reads from the store, so a change that was refused shows the old value again.
    private var goalValue: Binding<Int> {
        Binding(get: { store.data.settings.dailyGoal }, set: { _ = store.saveSettings(dailyGoal: $0) })
    }
    private var goal: some View {
        SettingsCard(symbol: "target", title: "Daily goal", colour: Theme.goal) {
            Stepper(value: goalValue, in: Prefs.goals) {
                Text(goalValue.wrappedValue == 0 ? "No goal" : "\(count(goalValue.wrappedValue, "Pomodoro")) a day")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("settings-goal")
        }
    }

    private var nextPhase: some View {
        let byItself = store.data.settings.autoAdvance
        return SettingsCard(symbol: "hand.tap.fill", title: "Next phase", colour: Theme.alerts) {
            HStack(spacing: Theme.gap) {
                ChoiceButton(title: "Starts by itself", symbol: nil, chosen: byItself, colour: Theme.alerts, id: "settings-next-itself") {
                    if !byItself { _ = store.saveSettings(autoAdvance: true) }
                }
                ChoiceButton(title: "Waits for a tap", symbol: nil, chosen: !byItself, colour: Theme.alerts, id: "settings-next-tap") {
                    if byItself { _ = store.saveSettings(autoAdvance: false) }
                }
            }
            Text("A template can say otherwise.").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private var chimes: some View {
        SettingsCard(symbol: "speaker.wave.2.fill", title: "Chimes and voice", colour: Theme.alerts) {
            if center.noticesOff {
                NoticeCard(text: "Notices are switched off for PomoTimer in this device's Settings: a phase change cannot ring while the app is not in front.", alarm: true, id: "notice-notices-off")
            }
            toggle("Chimes", nil, $center.soundOn, id: "settings-chimes")
            Divider()
            toggle("Voice says the next phase", "The voice speaks even when this \(Device.word) is locked or set to silent.", $center.voiceOn, id: "settings-voice")
            #if os(iOS)
            Divider()
            toggle("Keep the screen on while a session runs", nil, $center.keepAwake, id: "settings-awake")
            #endif
            Button { center.testAlert() } label: { Label("Test the chime", systemImage: "speaker.wave.2.fill") }
                .buttonStyle(TintButtonStyle(colour: Theme.alerts)).accessibilityIdentifier("settings-test-chime")
            Text("These switches are for this \(Device.word) only.").font(.footnote).foregroundStyle(.secondary)
        }
    }
    private func toggle(_ title: String, _ sub: String?, _ isOn: Binding<Bool>, id: String) -> some View {
        Toggle(isOn: isOn) {
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                if let sub { Text(sub).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .toggleStyle(.switch)
        .accessibilityIdentifier(id)
    }

    private var cloud: some View {
        SettingsCard(symbol: "icloud.fill", title: "iCloud", colour: Theme.storage) {
            VStack(alignment: .leading, spacing: 0) {
                Text(store.cloudLine).font(.body.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings-cloud")
                if let last = store.lastSynced {
                    Text("Last read \(last.formatted(date: .omitted, time: .shortened))").font(.subheadline).foregroundStyle(.secondary)
                }
                if store.conflictsMerged > 0 {
                    Text(count(store.conflictsMerged, "copy from two devices at once was merged in.", "copies from two devices at once were merged in."))
                        .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            Button { store.syncNow() } label: { Label(store.syncing ? "Syncing…" : "Sync now", systemImage: "arrow.triangle.2.circlepath") }
                .buttonStyle(TintButtonStyle(colour: Theme.storage)).accessibilityIdentifier("settings-sync")
        }
    }

    private var webApp: some View {
        SettingsCard(symbol: "square.and.arrow.down.fill", title: "Bring in from the web app", colour: Theme.storage) {
            Text("Choose the backup file you exported in the web app (Settings › Export).")
                .font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Button { brought = nil; picking = true } label: { Label("Choose the file", systemImage: "folder.fill") }
                .buttonStyle(TintButtonStyle(colour: Theme.storage)).accessibilityIdentifier("settings-bring-in")
            if let brought {
                Text(brought.words).font(.subheadline.weight(.semibold)).foregroundStyle(brought.failed ? Theme.warn : Color.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("settings-bring-in-result")
            }
        }
    }

    // MARK: Bringing in

    private func bringIn(_ picked: Result<URL, Error>) {
        guard case .success(let url) = picked else {
            brought = Brought(words: "The file could not be opened.", failed: true)
            return
        }
        // Nothing can be saved now (a newer version saved the data): the alert says so, not "not a backup".
        guard !store.refusesChanges() else { return }
        guard let added = store.bringIn(from: url) else {
            brought = Brought(words: "This is not a backup of the web app.", failed: true)
            return
        }
        guard !added.nothing else {
            brought = Brought(words: "Nothing new: everything in this file is already here.")
            return
        }
        var parts: [String] = []
        if added.templates > 0 { parts.append(count(added.templates, "template")) }
        if added.sessions > 0 { parts.append(count(added.sessions, "session")) }
        if added.goal { parts.append("the daily goal") }
        let last = parts.removeLast()
        brought = Brought(words: "Brought in: " + (parts.isEmpty ? last : parts.joined(separator: ", ") + " and " + last) + ".")
    }
}

/// The safety copies: make one now, or put everything back as it was in one (after keeping a copy of now).
struct SafetyCopiesScreen: View {
    @EnvironmentObject private var store: Store
    @State private var restoreURL: URL?
    @State private var note = ""
    /// What each copy holds, read in the background (a copy may still have to come from iCloud). Missing = not read yet.
    @State private var holds: [URL: CopyInfo] = [:]
    enum CopyInfo: Sendable { case holds(String), inCloud, unreadable }
    /// Raised to read the rows again (a copy asked of iCloud may have arrived).
    @State private var again = 0

    var body: some View {
        Page {
            Button { note = store.writeCopy(named: "Copy") ? "A copy was made and checked." : "The copy could not be made." } label: {
                Label("Make a copy now", systemImage: "plus")
            }
            .buttonStyle(MainButtonStyle(colour: Theme.storage)).accessibilityIdentifier("copies-make")
            if !note.isEmpty {
                Text(note).font(.subheadline).foregroundStyle(.secondary).padding(.leading, 4)
                    .fixedSize(horizontal: false, vertical: true).accessibilityIdentifier("copies-note")
            }
            PartHeading(text: "Put back", colour: Theme.storage).padding(.top, 4).padding(.leading, 4)
            Text("Tap a copy to put everything back as it was then. A copy of how it is now is kept first.")
                .font(.footnote).foregroundStyle(.secondary).padding(.leading, 4).fixedSize(horizontal: false, vertical: true)
            ForEach(store.safetyCopies, id: \.self) { url in
                Button { restoreURL = url } label: { row(url) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("copy-row-\(url.deletingPathExtension().lastPathComponent)")
            }
            if store.safetyCopies.isEmpty {
                Card { Text("None yet — the first is made with your first save of the day.").font(.subheadline).foregroundStyle(.secondary) }
            }
        }
        .navigationTitle("Safety copies")
        .inlineTitle()
        .tint(Theme.storage)
        .screenID("copies")
        .onAppear { store.refreshCopies() }
        .task(id: "\(store.safetyCopies.count) \(store.safetyCopies.first?.lastPathComponent ?? "") \(again)") {
            // One copy after the other, each shown as soon as it is read; one still in iCloud is asked for, not waited for.
            for u in store.safetyCopies {
                let info = await Task.detached(priority: .userInitiated) { () -> CopyInfo in
                    guard Copies.isOnDevice(u) else { try? FileManager.default.startDownloadingUbiquitousItem(at: u); return .inCloud }
                    guard let raw = try? Data(contentsOf: u), let d = try? JSONDecoder.app.decode(PomoData.self, from: raw) else { return .unreadable }
                    return .holds("\(count(d.liveTemplates.count, "template")) · \(count(d.liveSessions.count, "session"))")
                }.value
                if Task.isCancelled { return }
                holds[u] = info
            }
        }
        .confirmationDialog("Put everything back as it was in this copy?", isPresented: Binding(get: { restoreURL != nil }, set: { if !$0 { restoreURL = nil } }),
                            titleVisibility: .visible, presenting: restoreURL) { url in
            Button("Put back") { putBack(url) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("A copy of how it is now is kept first, so this can be undone.") }
    }

    private func row(_ url: URL) -> some View {
        Card {
            HStack(spacing: 8) {
                IconBadge(symbol: "lifepreserver.fill", colour: Theme.storage, size: 34)
                VStack(alignment: .leading, spacing: 0) {
                    Text(url.deletingPathExtension().lastPathComponent).font(.body.weight(.semibold)).foregroundStyle(.primary)
                    switch holds[url] {
                    case .some(.holds(let line)): Text(line).font(.subheadline).foregroundStyle(.secondary)
                    case .some(.inCloud): Text("Still coming from iCloud").font(.subheadline).foregroundStyle(.secondary)
                    case .some(.unreadable): Text("Cannot be read").font(.subheadline).foregroundStyle(Theme.warn)
                    case .none: Text("Reading …").font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }

    private func putBack(_ url: URL) {
        if !Copies.isOnDevice(url) {
            // Asked of iCloud again, and the rows are read again in a moment.
            try? FileManager.default.startDownloadingUbiquitousItem(at: url)
            holds[url] = .inCloud
            note = "This copy is still coming from iCloud. Try again in a moment."
            Task { try? await Task.sleep(nanoseconds: 3_000_000_000); again += 1 }
            return
        }
        note = store.restore(from: url) ? "Put back. A copy of before was kept." : "It could not be put back."
    }
}
