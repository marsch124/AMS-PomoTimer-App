import SwiftUI
import PomoCore

/// The first screen while no session is on: today's goal, the templates to start, the quick timer, today's figures.
/// A tap on a template starts it at once; holding it opens "Before you start".
struct HomeScreen: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var center: RunCenter
    @Environment(\.colorScheme) private var scheme
    @AppStorage("quickMinutes") private var quickMinutes = 25
    @State private var ownMinutes = false

    private static let quick = [5, 10, 15, 25, 45, 60]

    var body: some View {
        let sessions = store.data.liveSessions
        let today = Stats.today(sessions)
        let goal = store.data.settings.dailyGoal
        Page {
            notices
            if goal > 0 { GoalCard(done: today.pomodoros, goal: goal, streak: Stats.streak(sessions).current) }

            PartHeading(text: "Templates", colour: Theme.timer).padding(.top, 2).padding(.leading, 4)
            Text("Tap to start at once. Hold to set what you will work on first.")
                .font(.footnote).foregroundStyle(.secondary).padding(.leading, 4)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: Theme.gap)], spacing: Theme.gap) {
                ForEach(store.data.liveTemplates) { t in TemplateCard(template: t) }
            }
            if store.data.liveTemplates.isEmpty {
                Card { Text("No templates. Make one under Templates, or use the quick timer.").font(.subheadline).foregroundStyle(.secondary) }
            }

            PartHeading(text: "Quick timer", colour: Theme.history).padding(.top, 6).padding(.leading, 4)
            Card {
                VStack(alignment: .leading, spacing: 8) {
                    Text("One single Pomodoro, no other phases.").font(.footnote).foregroundStyle(.secondary)
                    HStack(spacing: 6) {
                        ForEach(HomeScreen.quick, id: \.self) { m in
                            ChoiceButton(title: "\(m)", symbol: nil, chosen: quickMinutes == m && !ownMinutes, colour: Theme.history, id: "quick-\(m)") {
                                quickMinutes = m; ownMinutes = false
                            }
                        }
                    }
                    if ownMinutes || !HomeScreen.quick.contains(quickMinutes) {
                        Stepper(value: $quickMinutes, in: 1...180) { Text("\(quickMinutes) min").font(.body.weight(.semibold)) }
                            .accessibilityIdentifier("quick-own")
                    } else {
                        Button("Another number of minutes") { ownMinutes = true }
                            .font(.subheadline).foregroundStyle(Theme.ink(Theme.history, scheme)).buttonStyle(.plain)
                            .accessibilityIdentifier("quick-other")
                    }
                    Button {
                        center.startQuick(minutes: quickMinutes)
                    } label: { Label("Start \(quickMinutes) min", systemImage: "play.fill") }
                        .buttonStyle(MainButtonStyle(colour: Theme.history))
                        .accessibilityIdentifier("quick-start")
                }
            }

            PartHeading(text: "Today", colour: Theme.history).padding(.top, 6).padding(.leading, 4)
            HStack(spacing: Theme.gap) {
                Figure(value: "\(today.pomodoros)", name: today.pomodoros == 1 ? "Pomodoro" : "Pomodoros")
                Figure(value: Span.text(today.focusSec), name: "Focus")
                Figure(value: "\(today.sessions)", name: today.sessions == 1 ? "Session" : "Sessions")
            }
            Text("AMS PomoTimer \(AppVersion.text)").font(.footnote).foregroundStyle(.secondary)
                .frame(maxWidth: .infinity).padding(.top, 6).accessibilityIdentifier("home-version")
        }
        .navigationTitle("PomoTimer")
        .screenID("home")
    }

    @ViewBuilder private var notices: some View {
        if let line = store.localProblem { NoticeCard(text: line, alarm: true, id: "notice-local") }
        if let line = store.saveProblem { NoticeCard(text: "Could not save to iCloud: \(line) Your changes are kept on this \(Device.word).", alarm: true, id: "notice-save") }
        if store.ownCopyUnreadable { NoticeCard(text: "What this \(Device.word) had kept for itself could not be read and was set aside. Something changed without iCloud may be missing.", alarm: true, id: "notice-own") }
        if let line = store.storageNotice { NoticeCard(text: line, id: "notice-storage") }
        if let added = store.broughtIn {
            Button { store.broughtIn = nil } label: {
                NoticeCard(text: "Brought in from the web app: \(HomeScreen.words(added)). Tap to close this line.", symbol: "info.circle.fill", id: "notice-brought")
            }
            .buttonStyle(.plain)
        }
        if let line = center.notice {
            Button { center.notice = nil } label: { NoticeCard(text: line + " Tap to close this line.", symbol: "info.circle.fill", id: "notice-link") }.buttonStyle(.plain)
        }
        if center.noticesOff {
            NoticeCard(text: "Notices are switched off for PomoTimer in this \(Device.word)'s Settings: a phase change cannot ring while the app is not in front.", alarm: true, id: "notice-notices")
        }
    }

    /// "1 template, 8 sessions and the daily goal".
    static func words(_ a: WebImport.Added) -> String {
        var parts: [String] = []
        if a.templates > 0 { parts.append(count(a.templates, "template")) }
        if a.sessions > 0 { parts.append(count(a.sessions, "session")) }
        if a.goal { parts.append("the daily goal") }
        guard let last = parts.popLast() else { return "nothing new" }
        return parts.isEmpty ? last : parts.joined(separator: ", ") + " and " + last
    }
}

/// Today's Pomodoros against the goal (amber): a ring that fills up, what is left, the days in a row.
private struct GoalCard: View {
    var done: Int
    var goal: Int
    var streak: Int
    var body: some View {
        Card(wash: Theme.goal) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().stroke(Theme.goal.opacity(0.25), lineWidth: 6)
                    Circle().trim(from: 0, to: min(1, Double(done) / Double(max(goal, 1))))
                        .stroke(Theme.goal, style: StrokeStyle(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90))
                    Text("\(done)").font(.title3.weight(.bold)).monospacedDigit()
                }
                .frame(width: 46, height: 46)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(done) of \(goal) Pomodoros today").font(.body.weight(.semibold))
                    HStack(spacing: 4) {
                        Text(done >= goal ? "Goal reached" : "\(goal - done) to go")
                        if streak > 0 {
                            Text("·")
                            Image(systemName: "flame.fill").foregroundStyle(Theme.goal).accessibilityHidden(true)
                            Text(count(streak, "day") + " in a row")
                        }
                    }
                    .font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("home-goal")
    }
}

/// One template to start: tap = start now, hold = "Before you start".
private struct TemplateCard: View {
    var template: Template
    @EnvironmentObject private var nav: Nav
    @EnvironmentObject private var center: RunCenter
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let colour = Theme.template(template.colour)
        HStack(spacing: 8) {
            IconBadge(symbol: template.symbol, colour: colour, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(template.name.isEmpty ? "Template" : template.name).font(.body.weight(.semibold)).lineLimit(1)
                HStack(spacing: 4) {
                    Text("\(Span.text(template.totalSeconds)) · \(count(template.steps.count, "phase")) · \(count(template.pomodoros, "Pomodoro"))")
                    if template.autoAdvance == false {
                        Image(systemName: "hand.tap.fill").foregroundStyle(Theme.alerts).accessibilityLabel("waits for a tap")
                    }
                }
                .font(.subheadline).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.85)
                PhaseStrip(steps: template.steps)
            }
            Spacer(minLength: 0)
            Image(systemName: "play.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(Theme.ink(colour, scheme)).accessibilityHidden(true)
        }
        .padding(Theme.inner)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.wash(colour, scheme), in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .contentShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .onTapGesture { center.start(template) }
        .onLongPressGesture(minimumDuration: 0.4) { nav.sheet = .start(template.id) }
        .contextMenu {
            Button { nav.sheet = .start(template.id) } label: { Label("Set up before starting", systemImage: "text.quote") }
            Button { nav.sheet = .editTemplate(template.id) } label: { Label("Change this template", systemImage: "pencil") }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Starts at once. Hold to set it up first.")
        .accessibilityAction(named: "Set up before starting") { nav.sheet = .start(template.id) }
        .accessibilityIdentifier("home-template-\(template.id)")
    }
}

/// A figure with its name right under it.
struct Figure: View {
    var value: String
    var name: String
    var colour: Color = Theme.history
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        VStack(spacing: 0) {
            Text(value).font(.title3.weight(.bold)).monospacedDigit().foregroundStyle(Theme.ink(colour, scheme)).lineLimit(1).minimumScaleFactor(0.7)
            Text(name).font(.subheadline).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.vertical, 6).padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .background(Theme.cardBack, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
