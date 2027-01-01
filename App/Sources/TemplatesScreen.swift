import SwiftUI
import PomoCore

/// A template's phases in order as one thin strip: each piece as wide as it is long, in its phase's colour.
struct PhaseStrip: View {
    var steps: [Step]
    var height: CGFloat = 8
    private let space: CGFloat = 2

    var body: some View {
        GeometryReader { g in
            let total = CGFloat(max(1, steps.reduce(0) { $0 + max(0, $1.seconds) }))
            let free = max(0, g.size.width - space * CGFloat(max(0, steps.count - 1)))
            HStack(spacing: space) {
                ForEach(Array(steps.enumerated()), id: \.offset) { _, step in
                    Rectangle().fill(Theme.phase(step.knownKind))
                        .frame(width: free * CGFloat(max(0, step.seconds)) / total)
                }
            }
        }
        .frame(height: height)
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

extension View {
    /// A place to type in on a card: the box that is seen, the same on iPhone, iPad and Mac.
    func inputBox() -> some View {
        textFieldStyle(.seen)
    }
    /// A card as a row of a List: no lines, no row colour, the page's own spacing.
    fileprivate func cardRow() -> some View {
        listRowInsets(EdgeInsets(top: Theme.gap / 2, leading: Theme.edge, bottom: Theme.gap / 2, trailing: Theme.edge))
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)
    }
}

// MARK: - The list

/// Templates: tap one to change it, hold and drag for his own order, "New template".
struct TemplatesScreen: View {
    @EnvironmentObject private var store: Store
    @EnvironmentObject private var nav: Nav
    @State private var removing: Template?
    @State private var restoring = false

    var body: some View {
        let live = store.data.liveTemplates
        List {
            ForEach(live) { t in
                Button { nav.sheet = .editTemplate(t.id) } label: { TemplateRow(template: t) }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("template-row-\(t.id)")
                    .contextMenu {
                        Button { _ = store.duplicateTemplate(t.id) } label: { Label("Duplicate", systemImage: "plus.square.on.square") }
                        Button(role: .destructive) { removing = t } label: { Label("Remove", systemImage: "trash") }
                    }
                    .cardRow()
            }
            .onMove { from, to in
                var ids = live.map(\.id)
                ids.move(fromOffsets: from, toOffset: to)
                _ = store.orderTemplates(ids)
            }
            if live.isEmpty {
                Card { Text("No templates. Make a new one, or bring the built-in ones back.").font(.subheadline).foregroundStyle(.secondary) }
                    .cardRow().moveDisabled(true)
            }
            if live.count > 1 {
                Text("Tap a template to change it. Hold and drag to change the order.")
                    .font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
                    .cardRow().moveDisabled(true)
            }
            Button { restoring = true } label: { Label("Restore built-in templates", systemImage: "arrow.counterclockwise") }
                .buttonStyle(TintButtonStyle(colour: Theme.templates))
                .accessibilityIdentifier("templates-restore")
                .confirmationDialog("Restore the built-in templates?", isPresented: $restoring, titleVisibility: .visible) {
                    Button("Restore") { _ = store.restoreBuiltIns() }
                    Button("Cancel", role: .cancel) {}
                } message: { Text("The five built-in templates go back to how they were at the start. Your own templates stay as they are.") }
                .cardRow().moveDisabled(true)
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 10)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
        .background(Theme.page)
        .safeAreaInset(edge: .bottom) {
            Button { nav.sheet = .newTemplate } label: { Label("New template", systemImage: "plus") }
                .buttonStyle(MainButtonStyle(colour: Theme.templates))
                .accessibilityIdentifier("templates-new")
                .frame(maxWidth: 640 - 2 * Theme.edge)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, Theme.edge).padding(.vertical, 6)
                .background(.bar)
        }
        .navigationTitle("Templates")
        .inlineTitle()
        .screenID("templates")
        .confirmationDialog("Remove “\(removing?.name ?? "")”?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
                            titleVisibility: .visible, presenting: removing) { t in
            Button("Remove", role: .destructive) { _ = store.removeTemplate(t.id) }
            Button("Cancel", role: .cancel) {}
        } message: { _ in Text("Sessions already in History stay.") }
    }
}

/// One template: its symbol, name, length, and its phases as a strip.
private struct TemplateRow: View {
    var template: Template
    @Environment(\.colorScheme) private var scheme

    private var line: String {
        [Span.text(template.totalSeconds), count(template.steps.count, "phase"), count(template.pomodoros, "Pomodoro")].joined(separator: " · ")
    }
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.gap) {
                HStack(spacing: 8) {
                    IconBadge(symbol: template.symbol, colour: Theme.template(template.colour), size: 38)
                    VStack(alignment: .leading, spacing: 0) {
                        Text(template.name).font(.body.weight(.semibold)).foregroundStyle(.primary).fixedSize(horizontal: false, vertical: true)
                        Text(line).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        if template.autoAdvance == false {
                            Label("waits for a tap", systemImage: "hand.tap.fill")
                                .font(.subheadline.weight(.medium)).foregroundStyle(Theme.ink(Theme.alerts, scheme))
                        }
                    }
                    Spacer(minLength: 0)
                }
                PhaseStrip(steps: template.steps)
            }
        }
        .contentShape(RoundedRectangle(cornerRadius: Theme.corner, style: .continuous))
    }
}

// MARK: - One template

/// A new template, or one to change: name, symbol, colour, how the next phase starts, tags and the phases.
struct TemplateSheet: View {
    private let templateID: String?
    @EnvironmentObject private var store: Store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.colorScheme) private var scheme
    @State private var tagList = false
    @State private var draft = Template()
    /// As it was when the page opened: a swipe down must not lose what was changed.
    @State private var before = Template()
    @State private var loaded = false
    @State private var triedToSave = false
    @State private var blockSize = 4
    @State private var removing = false

    init(templateID: String?) { self.templateID = templateID }

    private var colour: Color { Theme.template(draft.colour) }
    private var chosenColour: Int { ((draft.colour % Template.colours.count) + Template.colours.count) % Template.colours.count }
    /// What still has to be filled in; nil when it can be saved.
    private var missing: String? {
        let noName = draft.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        switch (noName, draft.steps.isEmpty) {
        case (true, true): return "Give it a name and add at least one phase."
        case (true, false): return "Give it a name."
        case (false, true): return "Add at least one phase."
        case (false, false): return nil
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    looks
                    nextPhase
                    tags
                    phasesHeading
                }
                .cardRow().moveDisabled(true)
                ForEach(draft.steps) { step in
                    StepRow(step: binding(step))
                        .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                            Button { remove(step.id) } label: { Label("Remove", systemImage: "trash") }.tint(Theme.warn)
                        }
                        #if os(macOS)
                        .contextMenu {
                            Button(role: .destructive) { remove(step.id) } label: { Label("Remove", systemImage: "trash") }
                        }
                        #endif
                        .cardRow()
                }
                .onMove { draft.steps.move(fromOffsets: $0, toOffset: $1) }
                Group {
                    if !draft.steps.isEmpty { phasesHint }
                    addPhase
                    addBlock
                    if templateID != nil { removeButton }
                }
                .cardRow().moveDisabled(true)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 10)
            .background(Theme.page)
            #if os(iOS)
            .scrollDismissesKeyboard(.interactively)
            #endif
            .safeAreaInset(edge: .top, spacing: 0) {
                // Always in sight, however far the page is scrolled.
                if triedToSave, let missing {
                    Text(missing)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.warn)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, Theme.edge + 4).padding(.vertical, 6)
                        .background(.bar)
                        .accessibilityIdentifier("template-missing")
                }
            }
            .navigationTitle(templateID == nil ? "New template" : "Template")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }.disabled(tagList).accessibilityIdentifier("template-cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    // 🚨 On the Mac this button would take plain Enter by itself, in the middle of typing.
                    Button("Save") { save() }.keyboardShortcut(.return, modifiers: .command).disabled(tagList).accessibilityIdentifier("template-save")
                }
            }
            .screenID("template-sheet")
        }
        .tint(Theme.templates)
        .interactiveDismissDisabled(draft != before)
        .notSavedAlert()
        .macSheet()
        .onAppear(perform: load)
    }

    // MARK: The parts

    private var looks: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.inner) {
                HStack(spacing: 8) {
                    IconBadge(symbol: draft.symbol, colour: colour, size: 38)
                    TextField("Name", text: $draft.name)
                        .font(.body.weight(.semibold))
                        .inputBox()
                        .accessibilityIdentifier("template-name")
                }
                PartHeading(text: "Symbol", colour: Theme.templates)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 40), spacing: Theme.gap)], spacing: Theme.gap) {
                    ForEach(symbols, id: \.self) { symbolButton($0) }
                }
                PartHeading(text: "Colour", colour: Theme.templates)
                HStack(spacing: 0) {
                    ForEach(Template.colours.indices, id: \.self) { colourButton($0) }
                }
            }
        }
    }
    /// The symbols to pick from; one this version does not offer (from a newer version) stays pickable.
    private var symbols: [String] { Template.symbols.contains(draft.symbol) ? Template.symbols : [draft.symbol] + Template.symbols }

    private func symbolButton(_ symbol: String) -> some View {
        let chosen = symbol == draft.symbol
        return Button { draft.symbol = symbol } label: {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(chosen ? Color.white : Theme.ink(colour, scheme))
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(chosen ? colour : Theme.wash(colour, scheme), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Symbol \(symbol.replacingOccurrences(of: ".", with: " "))")
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("template-symbol-\(symbol)")
    }

    private func colourButton(_ i: Int) -> some View {
        let chosen = i == chosenColour
        return Button { draft.colour = i } label: {
            Circle().fill(Theme.template(i))
                .frame(width: 28, height: 28)
                .padding(4)
                .overlay { if chosen { Circle().strokeBorder(Theme.template(i), lineWidth: 2.5) } }
                .frame(maxWidth: .infinity, minHeight: 40)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Colour \(i + 1)")
        .accessibilityAddTraits(chosen ? .isSelected : [])
        .accessibilityIdentifier("template-colour-\(i)")
    }

    private var nextPhase: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.gap) {
                PartHeading(text: "Next phase", colour: Theme.alerts)
                HStack(spacing: Theme.gap) {
                    ChoiceButton(title: "As in Settings", symbol: nil, chosen: draft.autoAdvance == nil, colour: Theme.alerts, id: "template-next-settings") { draft.autoAdvance = nil }
                    ChoiceButton(title: "Starts by itself", symbol: nil, chosen: draft.autoAdvance == true, colour: Theme.alerts, id: "template-next-itself") { draft.autoAdvance = true }
                    ChoiceButton(title: "Waits for a tap", symbol: nil, chosen: draft.autoAdvance == false, colour: Theme.alerts, id: "template-next-tap") { draft.autoAdvance = false }
                }
            }
        }
    }

    private var tags: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.gap) {
                PartHeading(text: "Tags", colour: Theme.history)
                TagPicker(tags: $draft.tags, known: store.data.allTags, isOpen: $tagList)
            }
        }
    }

    private var phasesHeading: some View {
        VStack(alignment: .leading, spacing: 4) {
            PartHeading(text: draft.steps.isEmpty ? "Phases" : "Phases · \(Span.text(draft.totalSeconds))", colour: Theme.timer)
            if draft.steps.isEmpty {
                Text("None yet: add them below.").font(.subheadline).foregroundStyle(.secondary)
            } else {
                PhaseStrip(steps: draft.steps)
            }
        }
        .padding(.horizontal, 4).padding(.top, 4)
    }

    private var phasesHint: some View {
        #if os(macOS)
        let words = "Drag a phase to change the order. Right-click it to remove it."
        #else
        let words = "Hold and drag a phase to change the order. Swipe it left to remove it."
        #endif
        return Text(words).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4)
    }

    private var addPhase: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.gap) {
                PartHeading(text: "Add a phase", colour: Theme.timer)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Theme.gap), count: 3), spacing: Theme.gap) {
                    ForEach(PhaseKind.allCases) { kind in
                        Button { withAnimation { draft.steps.append(Step(kind)) } } label: {
                            HStack(spacing: 4) {
                                Image(systemName: kind.symbol).font(.system(size: 17, weight: .bold))
                                Text(kind.title).lineLimit(1).minimumScaleFactor(0.75)
                            }
                            .padding(.horizontal, 4)
                        }
                        .buttonStyle(TintButtonStyle(colour: Theme.phase(kind)))
                        .accessibilityLabel("Add \(kind.title)")
                        .accessibilityIdentifier("template-add-\(kind.rawValue)")
                    }
                }
            }
        }
    }

    private var addBlock: some View {
        Card {
            VStack(alignment: .leading, spacing: Theme.gap) {
                PartHeading(text: "Add a Pomodoro block", colour: Theme.timer)
                Stepper(value: $blockSize, in: 1...8) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(count(blockSize, "Pomodoro")).font(.body.weight(.semibold))
                        if blockSize > 1 { Text("with a pause between them").font(.subheadline).foregroundStyle(.secondary) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .accessibilityIdentifier("template-block-size")
                Button { appendBlock() } label: { Label("Add \(count(blockSize, "Pomodoro"))", systemImage: "plus") }
                    .buttonStyle(TintButtonStyle(colour: Theme.timer))
                    .accessibilityIdentifier("template-add-block")
            }
        }
    }

    private var removeButton: some View {
        Button { removing = true } label: { Label("Remove template", systemImage: "trash") }
            .buttonStyle(TintButtonStyle(colour: Theme.warn))
            .accessibilityIdentifier("template-remove")
            .padding(.top, 4)
            .confirmationDialog("Remove this template?", isPresented: $removing, titleVisibility: .visible) {
                Button("Remove", role: .destructive) {
                    if let templateID, store.removeTemplate(templateID) { dismiss() }
                }
                Button("Cancel", role: .cancel) {}
            } message: { Text("Sessions already in History stay.") }
    }

    // MARK: What the buttons do

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let templateID {
            guard var t = store.data.template(templateID) else { dismiss(); return }
            // Two phases with the same id would move and change together.
            var seen = Set<String>()
            for i in t.steps.indices where !seen.insert(t.steps[i].id).inserted { t.steps[i].id = newID("step") }
            draft = t
        } else {
            draft.colour = store.data.liveTemplates.count % Template.colours.count
        }
        before = draft
    }

    /// One phase by its id, never by its place: a phase that was just removed must not be asked for by number.
    private func binding(_ step: Step) -> Binding<Step> {
        Binding(get: { draft.steps.first { $0.id == step.id } ?? step },
                set: { new in if let i = draft.steps.firstIndex(where: { $0.id == step.id }) { draft.steps[i] = new } })
    }
    private func remove(_ id: String) { withAnimation { draft.steps.removeAll { $0.id == id } } }

    private func appendBlock() {
        var block: [Step] = []
        for i in 0..<blockSize {
            if i > 0 { block.append(Step(.pause)) }
            block.append(Step(.focus))
        }
        withAnimation { draft.steps.append(contentsOf: block) }
    }

    private func save() {
        Keyboard.endEditing()
        Task { @MainActor in
            // A field hands over its last autocorrection when it lets go of the cursor: give it that moment.
            try? await Task.sleep(for: .milliseconds(60))
            triedToSave = true
            guard missing == nil else { return }
            var t = draft
            t.name = t.name.trimmingCharacters(in: .whitespacesAndNewlines)
            // The order may have changed on another device while this page was open.
            if let now = store.data.template(t.id) { t.order = now.order }
            if store.saveTemplate(t) { dismiss() }
        }
    }
}

/// One phase of a template: its kind's symbol, his own name for it, and how long it lasts.
private struct StepRow: View {
    @Binding var step: Step
    @State private var typed = ""
    @FocusState private var typing: Bool
    private static let most = 360

    private var kind: PhaseKind { step.knownKind }
    private var wholeMinutes: Bool { step.seconds >= 60 && step.seconds % 60 == 0 }

    var body: some View {
        Card {
            HStack(spacing: 8) {
                IconBadge(symbol: kind.symbol, colour: Theme.phase(kind), size: 32)
                TextField(kind.title, text: $step.label)
                    .font(.body)
                    .inputBox()
                    .accessibilityLabel("Name of this phase, \(kind.title)")
                    .accessibilityIdentifier("step-name-\(step.id)")
                if wholeMinutes {
                    HStack(spacing: 4) {
                        TextField("25", text: $typed)
                            .font(.body.monospacedDigit())
                            .multilineTextAlignment(.trailing)
                            .numberPad()
                            .focused($typing)
                            .inputBox()
                            .frame(width: 52)   // outside the box: the box takes 16 points of it
                            .accessibilityLabel("Minutes")
                            .accessibilityIdentifier("step-minutes-\(step.id)")
                        Text("min").font(.subheadline).foregroundStyle(.secondary).fixedSize()
                    }
                } else {
                    // Seconds that came with the template stay as they are until he changes the length.
                    Text(step.seconds < 60 ? Span.text(step.seconds) : Span.clock(TimeInterval(step.seconds)))
                        .font(.body.monospacedDigit()).fixedSize()
                }
                Stepper("Length of \(step.title)", onIncrement: { longer() }, onDecrement: { shorter() })
                    .labelsHidden()
                    .fixedSize()
                    .accessibilityIdentifier("step-length-\(step.id)")
            }
        }
        .onAppear { typed = "\(step.seconds / 60)" }
        .onChange(of: typed) { _, new in
            guard typing, let n = Int(new.filter(\.isNumber)), n > 0 else { return }
            let seconds = min(n, Self.most) * 60
            if step.seconds != seconds { step.seconds = seconds }
        }
        .onChange(of: step.seconds) { _, new in
            if min(Int(typed) ?? 0, Self.most) * 60 != new { typed = "\(new / 60)" }
        }
        .onChange(of: typing) { _, on in if !on { typed = "\(step.seconds / 60)" } }
    }

    private func longer() { step.seconds = max(step.seconds, min(step.seconds / 60 + 1, Self.most) * 60) }
    private func shorter() {
        guard step.seconds > 60 else { return }
        step.seconds = max(1, (step.seconds + 59) / 60 - 1) * 60
    }
}
