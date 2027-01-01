import SwiftUI
import PomoCore

/// "Before you start" (hold a template): what he will work on, tags, the number of Pomodoros and whether the
/// next phase waits for a tap — for this one session. The template itself is not changed.
struct StartSheet: View {
    let templateID: String
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var center: RunCenter
    @Environment(\.dismiss) private var dismiss
    @State private var intention = ""
    @State private var tagList = false
    @State private var tags: [String] = []
    @State private var pomodoros = 1
    @State private var waitForTap = false
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            if let template = store.data.template(templateID) {
                let own = pomodoros != template.pomodoros
                let shown = own ? template.withPomodoros(pomodoros) : template
                Page {
                    Card(wash: Theme.template(template.colour)) {
                        HStack(spacing: 8) {
                            IconBadge(symbol: template.symbol, colour: Theme.template(template.colour), size: 40)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(template.name).font(.body.weight(.semibold))
                                Text("\(Span.text(shown.totalSeconds)) · \(count(shown.steps.count, "phase")) · \(count(shown.pomodoros, "Pomodoro"))")
                                    .font(.subheadline).foregroundStyle(.secondary)
                                PhaseStrip(steps: shown.steps)
                            }
                        }
                    }
                    PartHeading(text: "What will you work on?", colour: Theme.history).padding(.top, 4).padding(.leading, 4)
                    Card {
                        TextField("e.g. Chapter four, first draft", text: $intention, axis: .vertical).lineLimit(1...3)
                            .textFieldStyle(.seen)
                            .accessibilityIdentifier("start-intention")
                    }
                    PartHeading(text: "Tags", colour: Theme.history).padding(.top, 4).padding(.leading, 4)
                    Card { TagPicker(tags: $tags, known: store.data.allTags, isOpen: $tagList) }

                    if template.pomodoros > 0 {
                        PartHeading(text: "Pomodoros", colour: Theme.timer).padding(.top, 4).padding(.leading, 4)
                        Card {
                            Stepper(value: $pomodoros, in: 1...max(12, template.pomodoros)) { Text(count(pomodoros, "Pomodoro")).font(.body.weight(.semibold)) }
                                .accessibilityIdentifier("start-pomodoros")
                        }
                    }
                    PartHeading(text: "Next phase", colour: Theme.alerts).padding(.top, 4).padding(.leading, 4)
                    HStack(spacing: Theme.gap) {
                        ChoiceButton(title: "Starts by itself", symbol: "play.fill", chosen: !waitForTap, colour: Theme.alerts, id: "start-auto") { waitForTap = false }
                        ChoiceButton(title: "Waits for a tap", symbol: "hand.tap.fill", chosen: waitForTap, colour: Theme.alerts, id: "start-wait") { waitForTap = true }
                    }
                    Button {
                        // A field hands over its last autocorrection when it lets go of the cursor: give it that moment.
                        Keyboard.endEditing()
                        Task { @MainActor in
                            try? await Task.sleep(for: .milliseconds(60))
                            center.start(template, intention: intention, tags: tags, pomodoros: own ? pomodoros : nil, waitForTap: waitForTap)
                            dismiss()
                        }
                    } label: { Label("Start", systemImage: "play.fill") }
                        .buttonStyle(MainButtonStyle(colour: Theme.timer))
                        .padding(.top, 6)
                        .accessibilityIdentifier("start-go")
                }
                .onAppear {
                    guard !loaded else { return }
                    loaded = true
                    tags = template.tags; pomodoros = max(1, template.pomodoros)
                    waitForTap = !(template.autoAdvance ?? store.data.settings.autoAdvance)
                }
                .navigationTitle("Before you start")
                .inlineTitle()
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() }.disabled(tagList).accessibilityIdentifier("start-cancel") }
                }
            } else {
                Text("This template is no longer there.").foregroundStyle(.secondary)
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            }
        }
        .macSheet(width: 460, height: 600)
        .screenID("start-sheet")
    }
}
