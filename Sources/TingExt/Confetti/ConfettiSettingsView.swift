import AppCore
import BobukUI
import SwiftUI

/// Letting go of a slider or picking a shape, palette or tone saves the change and fires a preview.
/// The emoji sets and palettes are edited in a sheet.
struct ConfettiSettingsView: View {
    let ext: ConfettiExtension
    @ObservedObject var config: ConfigStore
    @State private var draft = ConfettiSettings()
    @State private var editing: Editing?

    private enum Editing: String, Identifiable {
        case emojiSets, palettes
        var id: String { rawValue }
    }

    var body: some View {
        Form {
            Section {
                row("Pieces per cannon", value: Binding(get: { Double(draft.pieces) }, set: { draft.pieces = Int($0) }),
                    range: ConfettiSettings.piecesRange, step: 10, text: "\(draft.pieces)")
                row("Spread", value: $draft.spread, range: ConfettiSettings.spreadRange, step: 2,
                    text: "\(Int(draft.spread))°")
                row("Gravity", value: $draft.gravity, range: ConfettiSettings.gravityRange, step: 10,
                    text: "\(Int(draft.gravity)) pt/s²")
                row("Size", value: $draft.size, range: ConfettiSettings.sizeRange, step: 0.1,
                    text: String(format: "%.1f×", draft.size))
                HStack(alignment: .top) {
                    Text("Spread is each cannon's cone: narrow shoots a jet, wide a fan. Less gravity lets the pieces float longer. It ends once every piece has fallen off the screen.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 8)
                    Button("Reset") { change(Self.resetBurst) }
                        .disabled(draft.burstIsDefault)
                }
            } header: { SettingsSectionTitle("Burst") }

            Section {
                HStack {
                    shapePicker
                    Button("Edit Sets…") { editing = .emojiSets }
                }
                if draft.shape == .emoji {
                    Picker("Skin tone", selection: Binding(get: { draft.skinTone }, set: { tone in change { $0.skinTone = tone } })) {
                        ForEach(ConfettiSettings.SkinTone.allCases, id: \.self) { tone in
                            Text("\(tone.title)  \(tone.apply(to: "👍"))").tag(tone)
                        }
                    }
                    .disabled(!draft.takesSkinTone)
                    Text(draft.takesSkinTone
                         ? "For people and hands, such as 🎅 or 👍."
                         : "Nothing in this set takes a skin tone: only people and hands do, such as 🎅 or 👍, not faces like 🥳.")
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    HStack {
                        palettePicker
                        Button("Edit Palettes…") { editing = .palettes }
                    }
                    ConfettiSwatches(colors: draft.selectedPalette?.colors ?? [])
                }
            } header: { SettingsSectionTitle("Pieces") }

            Section {
                Button("Preview", action: ext.fire)
                Text("ting-ext://confetti").font(.system(size: 12, design: .monospaced)).textSelection(.enabled)
                Text("Bind the link in Ting, Shortcuts or a hotkey tool.").font(.caption).foregroundStyle(.secondary)
            } header: { SettingsSectionTitle("Fire") }
        }
        .tingSettingsForm()
        .onAppear { draft = config.config.confetti }
        .onChange(of: config.config.confetti) { _, saved in draft = saved }
        .sheet(item: $editing) { which in
            switch which {
            case .emojiSets: emojiSheet
            case .palettes: paletteSheet
            }
        }
    }

    // MARK: Pickers

    /// Drawn shapes by raw value, emoji sets as "set:<name>".
    private var shapePicker: some View {
        Picker("Shape", selection: Binding(get: {
            draft.shape == .emoji ? "set:" + (draft.selectedEmojiSet?.name ?? "") : draft.shape.rawValue
        }, set: pickShape)) {
            ForEach(ConfettiSettings.Shape.drawn, id: \.self) { Text($0.title).tag($0.rawValue) }
            if !draft.emojiSets.isEmpty {
                Divider()
                ForEach(draft.emojiSets, id: \.name) { set in
                    Text("\(set.name)  \(shown(set.emoji))").tag("set:" + set.name)
                }
            }
        }
    }

    /// A set's emoji in the chosen skin tone.
    private func shown(_ emoji: String) -> String {
        draft.skinTone.apply(to: emoji)
    }

    private var palettePicker: some View {
        Picker("Palette", selection: Binding(get: { draft.selectedPalette?.name ?? "" }, set: { name in
            change { $0.palette = name }
        })) {
            ForEach(draft.palettes, id: \.name) { Text($0.name).tag($0.name) }
        }
    }

    private func pickShape(_ id: String) {
        change { s in
            if id.hasPrefix("set:") {
                s.shape = .emoji
                s.emojiSet = String(id.dropFirst(4))
            } else {
                s.shape = ConfettiSettings.Shape(rawValue: id) ?? .mixed
            }
        }
    }

    // MARK: Sheets

    private var emojiSheet: some View {
        ConfettiSetsSheet(
            title: "Emoji sets", contentTitle: "Emoji", prompt: "🎉🥳🎈",
            defaults: ConfettiSettings.defaultEmojiSets.map { ConfettiSetRow(original: $0.name, name: $0.name, content: $0.emoji) },
            done: { rows in
                let rows = Self.cleaned(rows) { !ConfettiSettings.emoji(in: $0).isEmpty }
                change { s in
                    s.emojiSet = Self.carried(s.emojiSet, rows)
                    s.emojiSets = rows.map { .init(name: $0.name, emoji: $0.content) }
                }
            },
            rows: draft.emojiSets.map { ConfettiSetRow(original: $0.name, name: $0.name, content: $0.emoji) })
    }

    private var paletteSheet: some View {
        ConfettiSetsSheet(
            title: "Palettes", contentTitle: "Colors", prompt: "#FF0000, #00FF00, #0000FF",
            defaults: ConfettiSettings.defaultPalettes.map {
                ConfettiSetRow(original: $0.name, name: $0.name, content: $0.colors.joined(separator: ", "))
            },
            preview: { AnyView(ConfettiSwatches(colors: ConfettiSettings.colors(in: $0))) },
            done: { rows in
                let rows = Self.cleaned(rows) { !ConfettiSettings.colors(in: $0).isEmpty }
                change { s in
                    s.palette = Self.carried(s.palette, rows)
                    s.palettes = rows.map { .init(name: $0.name, colors: ConfettiSettings.colors(in: $0.content)) }
                }
            },
            rows: draft.palettes.map { ConfettiSetRow(original: $0.name, name: $0.name, content: $0.colors.joined(separator: ", ")) })
    }

    /// Drops rows with nothing usable; trims names, and numbers empty or repeated ones apart.
    private static func cleaned(_ rows: [ConfettiSetRow], keep: (String) -> Bool) -> [ConfettiSetRow] {
        var taken: Set<String> = []
        return rows.filter { keep($0.content) }.map { row in
            var row = row
            let base = row.name.trimmingCharacters(in: .whitespaces).isEmpty ? "Untitled" : row.name.trimmingCharacters(in: .whitespaces)
            var name = base
            var n = 2
            while taken.contains(name) { name = "\(base) \(n)"; n += 1 }
            taken.insert(name)
            row.name = name
            return row
        }
    }

    /// The selection after an edit: its row's new name if it was renamed, else the first row.
    private static func carried(_ selected: String, _ rows: [ConfettiSetRow]) -> String {
        rows.first { $0.original == selected }?.name ?? rows.first?.name ?? selected
    }

    // MARK: Saving

    private static func resetBurst(_ s: inout ConfettiSettings) {
        let d = ConfettiSettings()
        (s.pieces, s.spread, s.gravity, s.size) = (d.pieces, d.spread, d.gravity, d.size)
    }

    private func row(_ title: String, value: Binding<Double>, range: ClosedRange<Double>, step: Double,
                     text: String) -> some View {
        LabeledContent(title) {
            HStack {
                Slider(value: value, in: range, step: step) { editing in
                    if !editing { commit(draft) }
                }
                Text(text).monospacedDigit().foregroundStyle(.secondary).frame(width: 80, alignment: .trailing)
            }
        }
    }

    private func change(_ apply: (inout ConfettiSettings) -> Void) {
        var next = draft
        apply(&next)
        guard next != draft else { return }
        commit(next)
    }

    private func commit(_ settings: ConfettiSettings) {
        draft = settings
        config.config.confetti = settings
        ext.fire()
    }
}

private extension ConfettiSettings {
    var burstIsDefault: Bool {
        let d = ConfettiSettings()
        return pieces == d.pieces && spread == d.spread && gravity == d.gravity && size == d.size
    }
}

struct ConfettiSwatches: View {
    let colors: [String]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(Array(colors.compactMap(ConfettiSettings.rgb).enumerated()), id: \.offset) { _, c in
                Circle().fill(Color(red: c.red, green: c.green, blue: c.blue))
                    .overlay(Circle().strokeBorder(.secondary.opacity(0.5), lineWidth: 0.5))
                    .frame(width: 12, height: 12)
            }
        }
        .accessibilityHidden(true)
    }
}
