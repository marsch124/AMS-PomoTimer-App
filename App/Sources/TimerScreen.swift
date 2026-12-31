import SwiftUI
import PomoCore

/// The timer while a session is on: the phase's countdown in a ring of its colour, when the session ends, the
/// controls, and the list of phases to jump around in. Drawn twice a second from the run and the clock.
struct TimerScreen: View {
    @EnvironmentObject private var center: RunCenter
    @Environment(\.colorScheme) private var scheme
    @State private var askStop = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { timeline in
            if let run = center.run { content(run, now: max(timeline.date, Date())) }
        }
        .navigationTitle(center.run?.name ?? "Timer")
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                // The word, not only the square: a bar button drops the word when it has a symbol.
                Button("Stop") { askStop = true }
                    .accessibilityIdentifier("timer-stop")
            }
        }
        .confirmationDialog("Stop this session?", isPresented: $askStop, titleVisibility: .visible) {
            if center.worthKeeping { Button("Stop and keep in History") { center.stop(keep: true) } }
            Button("Stop and discard", role: .destructive) { center.stop(keep: false) }
            Button("Go on", role: .cancel) {}
        } message: {
            Text(center.worthKeeping ? "Kept: the Pomodoros and focus time so far go into History. Discarded: nothing is kept."
                                     : "Under a minute of focus so far: there is nothing to keep in History yet.")
        }
        // Another session has begun (a start link): the question was about the one before.
        .onChange(of: center.run?.id) { askStop = false }
        .screenID("timer")
    }

    @ViewBuilder private func content(_ run: Run, now: Date) -> some View {
        let kind = run.step?.knownKind ?? .focus
        let colour = run.state == .finished ? Theme.history : Theme.phase(kind)
        Page(maxWidth: 520) {
            if let line = center.notice {
                Button { center.notice = nil } label: { NoticeCard(text: line + " Tap to close this line.", symbol: "info.circle.fill", id: "timer-notice") }.buttonStyle(.plain)
            }
            if !run.intention.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "text.quote").foregroundStyle(Theme.history).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(run.intention).font(.subheadline).lineLimit(2)
                        // The PARAGON project the task belongs to, when a start link named it.
                        if let project = run.job?.projectTitle, project != run.intention {
                            Text(project).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
                        }
                    }
                }
                .padding(.horizontal, 4).accessibilityElement(children: .combine).accessibilityIdentifier("timer-intention")
            }

            ring(run, now: now, colour: colour)
            sessionLine(run, now: now)
            controls(run, now: now, colour: colour)

            PartHeading(text: "Phases", colour: Theme.timer).padding(.top, 6).padding(.leading, 4)
            VStack(spacing: 0) {
                ForEach(Array(run.steps.enumerated()), id: \.element.id) { i, step in
                    phaseRow(run, i, step)
                    if i < run.steps.count - 1 { Divider().padding(.leading, 44) }
                }
            }
            .background(Theme.cardBack, in: RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
            if run.state != .finished {
                Text("Tap a phase to jump to it.").font(.footnote).foregroundStyle(.secondary).padding(.leading, 4)
            }
        }
    }

    // MARK: Ring

    private func ring(_ run: Run, now: Date, colour: Color) -> some View {
        let done = run.state == .finished
        let waiting = run.state == .waiting
        return ZStack {
            Circle().stroke(colour.opacity(0.2), lineWidth: 14)
            Circle().trim(from: 0, to: done || waiting ? 1 : run.phaseProgress(now))
                .stroke(colour, style: StrokeStyle(lineWidth: 14, lineCap: .round)).rotationEffect(.degrees(-90))
            VStack(spacing: 2) {
                if done {
                    Image(systemName: "checkmark").font(.system(size: 44, weight: .bold)).foregroundStyle(colour)
                    Text(run.cutShort == true ? "Session ended" : "Session done").font(.title3.weight(.semibold))
                    Text("\(count(run.pomodoros, "Pomodoro")) · \(Span.text(Int(run.focusSec))) focus").font(.subheadline).foregroundStyle(.secondary)
                } else if waiting {
                    Image(systemName: "hand.tap.fill").font(.system(size: 40, weight: .bold)).foregroundStyle(Theme.alerts)
                    Text("\(run.title(of: run.index)) is done").font(.title3.weight(.semibold)).multilineTextAlignment(.center)
                    Text("Waiting for your tap").font(.subheadline).foregroundStyle(.secondary)
                } else {
                    Text(Span.clock(run.remaining(now))).font(.system(size: 54, weight: .semibold)).monospacedDigit()
                        .minimumScaleFactor(0.6).lineLimit(1).accessibilityIdentifier("timer-clock")
                    Label(run.title(of: run.index), systemImage: kindSymbol(run)).font(.title3.weight(.semibold)).foregroundStyle(Theme.ink(colour, scheme))
                    if run.state == .paused { Text("Paused").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary) }
                }
            }
            .padding(.horizontal, 26)
        }
        .frame(width: 250, height: 250)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("timer-ring")
    }
    private func kindSymbol(_ run: Run) -> String { (run.step?.knownKind ?? .focus).symbol }

    /// The whole session: how far it is, and when it ends.
    private func sessionLine(_ run: Run, now: Date) -> some View {
        VStack(spacing: 4) {
            ProgressView(value: run.sessionProgress(now)).tint(Theme.timer)
            HStack {
                Text("Phase \(min(run.index + 1, run.steps.count)) of \(run.steps.count)")
                Spacer()
                switch run.state {
                case .running: Text("Ends \(run.expectedEnd(now).formatted(date: .omitted, time: .shortened))")
                case .paused, .waiting: Text("\(Span.text(Int(run.sessionRemaining(now)))) left")
                case .finished: Text("Ended \((run.finishedAt ?? now).formatted(date: .omitted, time: .shortened))")
                }
            }
            .font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("timer-session")
    }

    // MARK: Controls

    @ViewBuilder private func controls(_ run: Run, now: Date, colour: Color) -> some View {
        switch run.state {
        case .running, .paused:
            HStack(spacing: Theme.gap) {
                small("−1 min", "minus", "timer-minus") { center.adjust(by: -60) }
                Button {
                    if run.state == .running { center.pause() } else { center.resume() }
                } label: { Label(run.state == .running ? "Pause" : "Resume", systemImage: run.state == .running ? "pause.fill" : "play.fill") }
                    .buttonStyle(MainButtonStyle(colour: colour))
                    .accessibilityIdentifier("timer-pause")
                small("+1 min", "plus", "timer-plus") { center.adjust(by: 60) }
            }
            HStack(spacing: Theme.gap) {
                small("Back", "backward.end.fill", "timer-back") { center.back() }
                small("Skip", "forward.end.fill", "timer-skip") { center.skip() }
            }
            Button { center.interrupted() } label: {
                Label(run.interruptions == 0 ? "Count an interruption" : "Count an interruption · \(run.interruptions) so far", systemImage: "hand.raised.fill")
            }
            .buttonStyle(TintButtonStyle(colour: Theme.alerts))
            .accessibilityIdentifier("timer-interrupted")
        case .waiting:
            if let next = run.nextStep {
                Button { center.startNext() } label: { Label("Start \(run.title(of: run.index + 1)) · \(Span.text(next.seconds))", systemImage: "play.fill") }
                    .buttonStyle(MainButtonStyle(colour: Theme.phase(next.knownKind)))
                    .accessibilityIdentifier("timer-next")
            }
            more
        case .finished:
            Button { center.stop(keep: true) } label: { Label("Done — keep in History", systemImage: "checkmark") }
                .buttonStyle(MainButtonStyle(colour: Theme.history))
                .accessibilityIdentifier("timer-done")
            more
        }
    }

    /// Not quite ready: reopen the phase that just ended.
    private var more: some View {
        HStack(spacing: Theme.gap) {
            Button { center.extend(minutes: 1) } label: { Label("1 min more", systemImage: "plus") }
                .buttonStyle(TintButtonStyle(colour: Theme.timer)).accessibilityIdentifier("timer-more-1")
            Button { center.extend(minutes: 5) } label: { Label("5 min more", systemImage: "plus") }
                .buttonStyle(TintButtonStyle(colour: Theme.timer)).accessibilityIdentifier("timer-more-5")
        }
    }

    private func small(_ title: String, _ symbol: String, _ id: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) { Label(title, systemImage: symbol).lineLimit(1).minimumScaleFactor(0.8) }
            .buttonStyle(TintButtonStyle(colour: Theme.timer))
            .accessibilityIdentifier(id)
    }

    // MARK: Phases

    private func phaseRow(_ run: Run, _ i: Int, _ step: Step) -> some View {
        let colour = Theme.phase(step.knownKind)
        let isNow = i == run.index && run.state != .finished
        let done = i < run.index || run.state == .finished || (i == run.index && run.state == .waiting)
        return Button {
            if run.state != .finished, i != run.index || run.state == .waiting { center.jump(to: i) }
        } label: {
            HStack(spacing: 8) {
                IconBadge(symbol: step.knownKind.symbol, colour: colour.opacity(done ? 0.45 : 1), size: 28)
                Text(run.title(of: i)).font(isNow ? .body.weight(.semibold) : .body).foregroundStyle(done ? .secondary : .primary)
                Spacer(minLength: 4)
                // No tick here: a phase behind us may have been skipped, and the tick means "done".
                if isNow { Image(systemName: "play.fill").font(.subheadline).foregroundStyle(Theme.timer).accessibilityLabel("on now") }
                Text(Span.text(step.seconds)).font(.subheadline).monospacedDigit().foregroundStyle(.secondary)
            }
            .padding(.vertical, 6).padding(.horizontal, Theme.inner)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("timer-phase-\(i)")
    }
}
