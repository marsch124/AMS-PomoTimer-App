import SwiftUI
import Charts
import PomoCore

// MARK: - Tags

/// Tags to pick: tap one to switch it on or off, or type another one. Six at most.
/// The suggested tags are always offered; `known` = the ones he has used before.
struct TagPicker: View {
    @Binding var tags: [String]
    var known: [String]
    @Environment(\.colorScheme) private var scheme
    @State private var typed = ""
    /// Typed here: stays in sight when switched off again.
    @State private var added: [String] = []
    @State private var full = false
    @FocusState private var typing: Bool

    init(tags: Binding<[String]>, known: [String]) {
        _tags = tags
        self.known = known
    }

    private var offered: [String] {
        var out: [String] = []
        for t in Tags.suggested + known where !out.contains(t) { out.append(t) }
        out = Array(out.prefix(24))
        for t in tags + added where !out.contains(t) { out.append(t) }
        return out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.gap) {
            TagFlow(spacing: Theme.gap) {
                ForEach(offered, id: \.self) { chip($0) }
            }
            HStack(spacing: Theme.gap) {
                TextField("Another tag", text: $typed)
                    .font(.body)
                    .autocorrectionDisabled()
                    .focused($typing)
                    .onSubmit { add() }
                    .inputBox()
                    .accessibilityIdentifier("tag-new")
                Button { add() } label: { Label("Add", systemImage: "plus").padding(.horizontal, 12) }
                    .buttonStyle(TintButtonStyle(colour: Theme.history, height: 36))
                    .fixedSize()
                    .accessibilityIdentifier("tag-add")
            }
            if full {
                Text("Six tags at most: switch one off first.").font(.subheadline).foregroundStyle(.secondary)
                    .accessibilityIdentifier("tag-full")
            }
        }
        // A tag typed but not added yet is taken when he leaves the field (or saves the page).
        .onChange(of: typing) { _, on in if !on { add() } }
    }

    private func chip(_ tag: String) -> some View {
        let on = tags.contains(tag)
        return Button { toggle(tag) } label: {
            Text(tag).font(.subheadline.weight(.semibold)).lineLimit(1)
                .foregroundStyle(on ? Color.white : Theme.ink(Theme.history, scheme))
                .padding(.horizontal, 12)
                .frame(minHeight: 34)
                .background(on ? Theme.history : Theme.wash(Theme.history, scheme), in: Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityIdentifier("tag-\(tag)")
    }

    private func toggle(_ tag: String) {
        full = false
        if tags.contains(tag) { tags.removeAll { $0 == tag } } else { put(tag) }
    }
    private func add() {
        guard let tag = Tags.clean([typed]).first else { return }
        typed = ""
        if !added.contains(tag) { added.append(tag) }
        put(tag)
    }
    private func put(_ tag: String) {
        guard !tags.contains(tag) else { return }
        if tags.count >= 6 { full = true } else { tags.append(tag) }
    }
}

/// Chips side by side, on to the next line when the line is full.
private struct TagFlow: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let r = arrange(proposal.width ?? .infinity, subviews)
        return CGSize(width: r.width, height: r.height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let r = arrange(bounds.width, subviews)
        for (i, frame) in r.frames.enumerated() {
            subviews[i].place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }
    private func arrange(_ width: CGFloat, _ subviews: Subviews) -> (frames: [CGRect], width: CGFloat, height: CGFloat) {
        var frames: [CGRect] = []
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            var size = v.sizeThatFits(.unspecified)
            size.width = min(size.width, width)
            if x > 0, x + size.width > width { x = 0; y += line + spacing; line = 0 }
            frames.append(CGRect(origin: CGPoint(x: x, y: y), size: size))
            x += size.width + spacing
            line = max(line, size.height)
            widest = max(widest, x - spacing)
        }
        return (frames, widest, y + line)
    }
}

// MARK: - History

/// "50 min focus"; nothing yet = "0 min focus", not "0 s".
private func focusText(_ seconds: Int) -> String { (seconds > 0 ? Span.text(seconds) : "0 min") + " focus" }
private func clockTime(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }

/// History: the figures, days in a row, the charts, focus per tag, and every session, newest first.
struct HistoryScreen: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var nav: Nav
    @Environment(\.colorScheme) private var scheme

    private struct DayGroup: Identifiable {
        var id: String
        var sessions: [Session]
    }
    /// Newest day first; the sessions come in newest first already.
    private func byDay(_ sessions: [Session]) -> [DayGroup] {
        var out: [DayGroup] = []
        for s in sessions {
            let day = Day.text(s.startedAt)
            if out.last?.id == day { out[out.count - 1].sessions.append(s) } else { out.append(DayGroup(id: day, sessions: [s])) }
        }
        return out
    }

    var body: some View {
        let sessions = store.data.liveSessions
        Page {
            if sessions.isEmpty {
                empty
            } else {
                HStack(spacing: Theme.gap) {
                    figures("Today", Stats.today(sessions), id: "history-today")
                    figures("This week", Stats.sum(Stats.thisWeek(sessions)), id: "history-week")
                    figures("All time", Stats.sum(sessions), id: "history-all")
                }
                .fixedSize(horizontal: false, vertical: true)
                streak(sessions)
                fourWeeks(sessions)
                hours(sessions)
                tagsThisWeek(sessions)
                LazyVStack(alignment: .leading, spacing: Theme.gap) {
                    ForEach(byDay(sessions)) { day in
                        PartHeading(text: niceDay(day.id), colour: Theme.history).padding(.leading, 4).padding(.top, 4)
                        ForEach(day.sessions) { s in
                            Button { nav.sheet = .session(s.id, justEnded: false) } label: { SessionRow(session: s) }
                                .buttonStyle(.plain)
                                .accessibilityIdentifier("session-row-\(s.id)")
                        }
                    }
                }
            }
        }
        .navigationTitle("History")
        .inlineTitle()
        .screenID("history")
    }

    /// A device still waiting for iCloud never says "nothing here".
    private var empty: some View {
        let waiting = store.fileState == .looking || store.fileState == .waiting
        return Card(wash: Theme.history) {
            HStack(spacing: 8) {
                IconBadge(symbol: "chart.bar.fill", colour: Theme.history, size: 38)
                Text(waiting ? "Looking for your sessions in iCloud …" : "No sessions yet: each one you finish shows here.")
                    .font(.body).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("history-empty")
    }

    private func figures(_ title: String, _ sum: Stats.Sum, id: String) -> some View {
        Card(wash: Theme.history) {
            VStack(alignment: .leading, spacing: 0) {
                PartHeading(text: title, colour: Theme.history)
                Text("\(sum.pomodoros)").font(.title.weight(.bold).monospacedDigit())
                Text(sum.pomodoros == 1 ? "Pomodoro" : "Pomodoros").font(.subheadline.weight(.semibold))
                Text("\(focusText(sum.focusSec))").font(.subheadline).foregroundStyle(.secondary)
                Text(count(sum.sessions, "session")).font(.subheadline).foregroundStyle(.secondary)
            }
            .lineLimit(1).minimumScaleFactor(0.75)
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    @ViewBuilder private func streak(_ sessions: [Session]) -> some View {
        let s = Stats.streak(sessions)
        if s.longest > 0 {
            Card {
                HStack(spacing: 8) {
                    IconBadge(symbol: "flame.fill", colour: Theme.goal, size: 30)
                    Text(s.current > 0 ? "\(count(s.current, "day")) in a row · longest \(s.longest)" : "No days in a row now · longest \(s.longest)")
                        .font(.body.weight(.semibold)).foregroundStyle(Theme.ink(Theme.goal, scheme))
                    Spacer(minLength: 0)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("history-streak")
        }
    }

    // MARK: Charts

    private struct Bar: Identifiable {
        var id: Int
        var day: Date
        var minutes: Double
    }

    private func fourWeeks(_ sessions: [Session]) -> some View {
        let bars = Stats.lastDays(sessions, days: 28).enumerated().compactMap { n, b in
            Day.date(b.day).map { Bar(id: n, day: $0, minutes: Double(b.focusSec) / 60) }
        }
        return Card {
            VStack(alignment: .leading, spacing: 4) {
                PartHeading(text: "Last four weeks · minutes of focus a day", colour: Theme.timer)
                if bars.contains(where: { $0.minutes > 0 }) {
                    Chart(bars) { bar in
                        BarMark(x: .value("Day", bar.day, unit: .day), y: .value("Minutes of focus", bar.minutes))
                            .foregroundStyle(Theme.timer)
                            .cornerRadius(2)
                    }
                    .chartXAxis {
                        AxisMarks(values: .stride(by: .day, count: 7)) { _ in
                            AxisGridLine()
                            AxisValueLabel(format: .dateTime.day().month(.abbreviated))
                        }
                    }
                    .frame(height: 140)
                } else {
                    Text("No focus in these four weeks.").font(.subheadline).foregroundStyle(.secondary)
                }
            }
        }
        .screenID("history-weeks")
    }

    @ViewBuilder private func hours(_ sessions: [Session]) -> some View {
        let all = Stats.byHour(sessions)
        if all.contains(where: { $0 > 0 }) {
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    PartHeading(text: "By hour of day · minutes of focus", colour: Theme.timer)
                    Chart(Array(all.enumerated()), id: \.offset) { hour, seconds in
                        // Two numbers: start and end say that the bar stands up.
                        BarMark(x: .value("Hour", hour), yStart: .value("From", 0.0), yEnd: .value("Minutes of focus", Double(seconds) / 60), width: .fixed(8))
                            .foregroundStyle(Theme.timer)
                            .cornerRadius(2)
                    }
                    .chartXScale(domain: -1...24)
                    .chartXAxis {
                        AxisMarks(values: [0, 6, 12, 18]) { value in
                            AxisGridLine()
                            AxisValueLabel { if let h = value.as(Int.self) { Text(String(format: "%02d:00", h)) } }
                        }
                    }
                    .frame(height: 120)
                }
            }
            .screenID("history-hours")
        }
    }

    @ViewBuilder private func tagsThisWeek(_ sessions: [Session]) -> some View {
        let list = Stats.tagsThisWeek(sessions)
        if !list.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 4) {
                    PartHeading(text: "Focus per tag this week", colour: Theme.history)
                    ForEach(Array(list.enumerated()), id: \.offset) { _, row in
                        HStack(spacing: 8) {
                            Image(systemName: "tag.fill").font(.system(size: 17, weight: .semibold)).foregroundStyle(Theme.history).accessibilityHidden(true)
                            Text(row.tag).font(.body)
                            Text(Span.text(row.focusSec)).font(.body.weight(.semibold).monospacedDigit())
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .screenID("history-tags")
        }
    }
}

/// One session in the list.
private struct SessionRow: View {
    var session: Session

    private var line: String {
        var parts = [clockTime(session.startedAt), count(session.pomodoros, "Pomodoro"), "\(focusText(session.focusSec))"]
        if !session.completed { parts.append("stopped early") }
        if session.interruptions > 0 { parts.append(count(session.interruptions, "interruption")) }
        return parts.joined(separator: " · ")
    }
    private var hasNote: Bool { !session.note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        Card {
            HStack(spacing: 8) {
                IconBadge(symbol: session.symbol, colour: Theme.template(session.colour), size: 36)
                VStack(alignment: .leading, spacing: 0) {
                    Text(session.name).font(.body.weight(.semibold)).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
                    Text(line).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    if !session.intention.isEmpty {
                        Text(session.intention).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                    }
                }
                Spacer(minLength: 4)
                if hasNote {
                    Image(systemName: "text.quote").font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.history)
                        .accessibilityLabel("Has a closing note")
                }
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }
}

// MARK: - One session

/// One session: its figures, and what he can still write to it — the closing note, what he meant to work on, tags.
/// `justEnded`: opened by itself when the session ended.
struct SessionSheet: View {
    private let sessionID: String
    private let justEnded: Bool
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var session: Session?
    @State private var note = ""
    @State private var intention = ""
    @State private var tags: [String] = []
    @State private var removing = false

    init(sessionID: String, justEnded: Bool) {
        self.sessionID = sessionID
        self.justEnded = justEnded
    }

    private var changed: Bool {
        guard let session else { return false }
        return note != session.note || intention != session.intention || tags != session.tags
    }

    var body: some View {
        NavigationStack {
            Page {
                if let session {
                    figures(session)
                    noteCard
                    intentionCard
                    tagsCard
                    if !justEnded { removeButton }
                }
            }
            #if os(iOS)
            .scrollDismissesKeyboard(.interactively)
            #endif
            .navigationTitle(justEnded ? "Session done" : (session?.name ?? "Session"))
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(justEnded ? "Later" : "Cancel") { dismiss() }.accessibilityIdentifier("session-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    // 🚨 On the Mac this button would take plain Enter by itself, in the middle of typing.
                    Button("Save") { save() }.keyboardShortcut(.return, modifiers: .command).accessibilityIdentifier("session-save")
                }
            }
            .screenID("session-sheet")
        }
        .tint(Theme.history)
        .interactiveDismissDisabled(changed)
        .notSavedAlert()
        .macSheet()
        .onAppear(perform: load)
    }

    // MARK: The parts

    private func figures(_ s: Session) -> some View {
        Card(wash: Theme.history) {
            VStack(alignment: .leading, spacing: Theme.gap) {
                HStack(spacing: 8) {
                    IconBadge(symbol: s.symbol, colour: Theme.template(s.colour), size: 38)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(s.name).font(.headline).fixedSize(horizontal: false, vertical: true)
                        Text("\(niceDay(Day.text(s.startedAt))), \(clockTime(s.startedAt)) – \(clockTime(s.endedAt))")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                figure("timer", Theme.timer, "\(count(s.pomodoros, "Pomodoro")) · \(focusText(s.focusSec))")
                if s.phasesTotal > 0 {
                    figure("checkmark", Theme.storage, "\(s.phasesDone) of \(count(s.phasesTotal, "phase")) done" + (s.completed ? "" : " · stopped early"))
                } else if !s.completed {
                    figure("checkmark", Theme.storage, "Stopped early")
                }
                figure("hand.raised.fill", Theme.alerts, s.interruptions == 0 ? "No interruptions" : count(s.interruptions, "interruption"))
            }
        }
        .screenID("session-figures")
    }
    private func figure(_ symbol: String, _ colour: Color, _ words: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 18, weight: .semibold)).foregroundStyle(colour).frame(width: 38).accessibilityHidden(true)
            Text(words).font(.body.weight(.medium)).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var noteCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.gap) {
                PartHeading(text: "Closing note", colour: Theme.history)
                // 🚨 A TextEditor, not a TextField: on the Mac Enter in a field presses Save, here it makes a new line.
                TextEditor(text: $note)
                    .font(.body)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 96, maxHeight: 220)
                    .padding(.horizontal, 4).padding(.vertical, 2)
                    .background(Theme.page, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .accessibilityLabel("Closing note")
                    .accessibilityIdentifier("session-note")
                #if os(macOS)
                Text("Enter is a new line, ⌘Enter saves, Esc is \(justEnded ? "Later" : "Cancel").").font(.footnote).foregroundStyle(.secondary)
                #else
                Text("Enter is a new line; only Save saves.").font(.footnote).foregroundStyle(.secondary)
                #endif
            }
        }
    }

    private var intentionCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.gap) {
                PartHeading(text: "What you meant to work on", colour: Theme.timer)
                TextField("One line", text: $intention)
                    .font(.body)
                    .inputBox()
                    .accessibilityIdentifier("session-intention")
            }
        }
    }

    private var tagsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.gap) {
                PartHeading(text: "Tags", colour: Theme.history)
                TagPicker(tags: $tags, known: store.data.allTags)
            }
        }
    }

    private var removeButton: some View {
        Button { removing = true } label: { Label("Remove session", systemImage: "trash") }
            .buttonStyle(TintButtonStyle(colour: Theme.warn))
            .accessibilityIdentifier("session-remove")
            .padding(.top, 4)
            .confirmationDialog("Remove this session from History?", isPresented: $removing, titleVisibility: .visible) {
                Button("Remove", role: .destructive) { if store.removeSession(sessionID) { dismiss() } }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Its Pomodoros and focus time no longer count.") }
    }

    // MARK: What the buttons do

    private func load() {
        guard session == nil else { return }
        guard let s = store.data.session(sessionID) else { dismiss(); return }
        session = s
        note = s.note; intention = s.intention; tags = s.tags
    }

    private func save() {
        Keyboard.endEditing()
        Task { @MainActor in
            // A tag still being typed is handed over when its field lets go of the cursor.
            try? await Task.sleep(nanoseconds: 60_000_000)
            // Only what this page changes, on the newest copy of the session.
            guard var s = store.data.session(sessionID) ?? session else { return }
            s.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
            s.intention = intention.trimmingCharacters(in: .whitespacesAndNewlines)
            s.tags = tags
            if store.saveSession(s) { dismiss() }
        }
    }
}
