import ActivityKit
import SwiftUI
import WidgetKit

/// The card on the Lock Screen and in the Dynamic Island while a session runs: the phase on now in its colour,
/// its countdown, and what comes next. The countdown is drawn by the iPhone itself, so it runs while the app sleeps.
struct PomoCardLive: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: PomoCardAttributes.self) { context in
            LockFace(name: context.attributes.name, state: context.state)
                .padding(.horizontal, 14).padding(.vertical, 10)
                .activityBackgroundTint(Color.black.opacity(0.55))
                .activitySystemActionForegroundColor(.white)
                .widgetURL(PomoCardLink.timer)
        } dynamicIsland: { context in
            let face = Face(context.state)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(face.title, systemImage: face.symbol).font(.headline).foregroundStyle(face.colour).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    face.clock.font(.title2.weight(.semibold).monospacedDigit()).frame(maxWidth: 96, alignment: .trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        face.bar
                        Text(face.line).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
            } compactLeading: {
                Image(systemName: face.symbol).foregroundStyle(face.colour)
            } compactTrailing: {
                face.clock.font(.body.weight(.semibold).monospacedDigit()).foregroundStyle(face.colour).frame(maxWidth: 56)
            } minimal: {
                Image(systemName: face.symbol).foregroundStyle(face.colour)
            }
            .widgetURL(PomoCardLink.timer)
        }
    }
}

/// What the card says at the moment it is drawn.
private struct Face {
    let title: String
    let symbol: String
    let colour: Color
    let line: String
    private let state: PomoCardAttributes.ContentState
    private let leg: PomoCardAttributes.Leg?
    private let over: Bool

    init(_ s: PomoCardAttributes.ContentState) {
        state = s
        let at = s.now()
        leg = at.leg; over = at.over
        let kind = at.leg?.kind ?? "focus"
        colour = PomoCardColour.of(kind)
        func mins(_ l: PomoCardAttributes.Leg) -> String { "\(max(1, Int((l.end.timeIntervalSince(l.start) / 60).rounded()))) min" }
        switch s.state {
        case "finished":
            title = "Session done"; symbol = "checkmark"; line = "Open the app to finish."
        case "waiting":
            title = (at.leg?.title ?? "Phase") + " is done"; symbol = "hand.tap.fill"
            line = s.nextTitle.map { "Open the app to start \($0)." } ?? "Open the app to go on."
        case "paused":
            title = at.leg?.title ?? "Paused"; symbol = "pause.fill"; line = "Paused"
        default:
            if at.over {
                title = "Session done"; symbol = "checkmark"; line = "Open the app to finish."
            } else {
                title = at.leg?.title ?? ""; symbol = PomoCardColour.symbol(kind)
                let end = s.legs.last?.end
                let ends = end.map { " · ends " + $0.formatted(date: .omitted, time: .shortened) } ?? ""
                line = (at.next.map { "Next: \($0.title) \(mins($0))" } ?? "Last phase") + ends
            }
        }
    }

    @ViewBuilder var clock: some View {
        if state.state == "running", !over, let leg {
            Text(timerInterval: Date()...max(leg.end, Date().addingTimeInterval(1)), countsDown: true).multilineTextAlignment(.trailing)
        } else if state.state == "paused", let left = state.pausedLeft {
            Text(String(format: "%d:%02d", Int(left.rounded(.up)) / 60, Int(left.rounded(.up)) % 60))
        } else {
            Image(systemName: symbol)
        }
    }

    @ViewBuilder var bar: some View {
        if state.state == "running", !over, let leg {
            ProgressView(timerInterval: leg.start...max(leg.end, leg.start.addingTimeInterval(1)), countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(colour)
        } else {
            Capsule().fill(colour.opacity(0.5)).frame(height: 4)
        }
    }
}

private struct LockFace: View {
    let name: String
    let state: PomoCardAttributes.ContentState
    var body: some View {
        let face = Face(state)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Label(face.title, systemImage: face.symbol).font(.headline).foregroundStyle(face.colour).lineLimit(1)
                Spacer(minLength: 8)
                face.clock.font(.title.weight(.semibold).monospacedDigit()).foregroundStyle(.white).frame(maxWidth: 120, alignment: .trailing)
            }
            face.bar
            HStack {
                Text(face.line).lineLimit(1)
                Spacer(minLength: 8)
                Text(name).lineLimit(1)
            }
            .font(.caption).foregroundStyle(.white.opacity(0.75))
        }
    }
}
