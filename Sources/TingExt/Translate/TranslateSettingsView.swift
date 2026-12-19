// Translate settings: DeepL key, network, opening and forgetting, Return, dictionary and learn.
import AppKit
import BobukCore
import BobukSystem
import BobukUI
import TranslateCore
import SwiftUI

struct TranslateSettingsView: View {
    @ObservedObject var store: SettingsStore
    let theme: ThemeStore
    @State private var key = ""
    @State private var hotkeyText = ""

    private var palette: PickerPalette { theme.pickerPalette }
    private var muted: Color { Color(nsColor: palette.secondary) }

    var body: some View {
        Form {
            Section("DeepL") {
                SecureField("API key", text: $key)
                    .onSubmit { store.setDeepLKey(key) }
                HStack {
                    Text(store.deepLKey.isEmpty ? "No key saved" : (store.deepLKey.hasSuffix(":fx") ? "Saved · free plan" : "Saved · pro plan"))
                        .foregroundStyle(muted)
                    Spacer()
                    Button("Save key") { store.setDeepLKey(key) }.disabled(key == store.deepLKey)
                }
            }
            Section("Network") {
                Toggle("Use the macOS proxy settings", isOn: Binding(
                    get: { store.settings.proxy == .system },
                    set: { store.settings.proxy = $0 ? .system : .none }))
                Text("Off: Translate connects directly, like curl, which does not read the macOS proxy settings. On: Apple's networking component (URLSession) applies them, including an auto-configuration (PAC) script.")
                    .foregroundStyle(muted)
            }
            Section("Opening") {
                Toggle("Global hotkey", isOn: $store.settings.hotkeyEnabled)
                if store.settings.hotkeyEnabled {
                    HStack {
                        TextField("option+cmd+t", text: $hotkeyText).onSubmit(applyHotkey)
                        Text(Hotkey(string: hotkeyText)?.display ?? "not a hotkey").foregroundStyle(muted)
                        Button("Set", action: applyHotkey).disabled(Hotkey(string: hotkeyText) == nil)
                    }
                }
                Picker("Forget the text after", selection: $store.settings.forgetAfterMinutes) {
                    ForEach(Self.forgetChoices(including: store.settings.forgetAfterMinutes), id: \.self) { minutes in
                        Text(minutes == 0 ? "Never" : "\(minutes) min").tag(minutes)
                    }
                }
            }
            Section {
                Picker("Return", selection: $store.settings.returnAction) {
                    Text("↩ copies, ⌘↩ pastes").tag(TranslateSettings.ReturnAction.copy)
                    Text("↩ pastes, ⌘↩ copies").tag(TranslateSettings.ReturnAction.paste)
                }
                if !AccessibilityPermission.isTrusted {
                    HStack {
                        Text("Pasting needs Ting Ext in Privacy & Security › Accessibility.").foregroundStyle(muted)
                        Spacer()
                        Button("Open") { AccessibilityPermission.openSettings() }
                    }
                }
            }
            Section("Details") {
                Toggle("Show details beside the translations", isOn: $store.settings.showDetails)
                Text("The dictionary entry, or the selected row's full text. ⌘D shows or hides them for the current text.")
                    .foregroundStyle(muted)
            }
            Section("Dictionary") {
                LabeledContent("Entries for") {
                    HStack(spacing: 14) {
                        ForEach(Language.allCases, id: \.self) { language in
                            Toggle(language.badge, isOn: dictionaryBinding(language))
                        }
                    }
                }
                Toggle("Synonyms of one word (English thesaurus; Polish and Russian through DeepL)",
                       isOn: $store.settings.synonyms)
                Picker("Pronunciation", selection: $store.settings.pronunciation) {
                    Text("American respelling").tag(TranslateSettings.Pronunciation.american)
                    Text("British IPA").tag(TranslateSettings.Pronunciation.british)
                }
                if store.settings.pronunciation == .british, !DictionaryService.britishAvailable {
                    Text("Turn on Oxford Dictionary of English in Dictionary › Settings; until then the American entry shows.")
                        .foregroundStyle(muted)
                }
            }
            Section("Learn") {
                Toggle("Save entries with ⌘L to an Anki CSV", isOn: $store.settings.learnEnabled)
                if store.settings.learnEnabled {
                    Picker("Card front", selection: $store.settings.learnFront) {
                        Text("English").tag(TranslateSettings.LearnFront.english)
                        Text("What I typed").tag(TranslateSettings.LearnFront.typed)
                    }
                    HStack {
                        Text(store.learnURL.path.replacingOccurrences(of: NSHomeDirectory(), with: "~")).foregroundStyle(muted)
                            .lineLimit(1).truncationMode(.middle)
                        Spacer()
                        Button("Reveal in Finder") { store.revealLearnFile() }
                    }
                }
            }
            Section("Files") {
                Text(ConfigStore.paths.config.path.replacingOccurrences(of: NSHomeDirectory(), with: "~"))
                    .foregroundStyle(muted).textSelection(.enabled)
                if let problem = store.problem {
                    Text(problem).foregroundStyle(Color(nsColor: .systemRed))
                }
            }
        }
        .tingSettingsForm()
        .onAppear {
            key = store.deepLKey
            hotkeyText = store.settings.hotkey
        }
    }

    private func dictionaryBinding(_ language: Language) -> Binding<Bool> {
        Binding(
            get: { store.settings.dictionaries.contains(language) },
            set: { on in
                var list = store.settings.dictionaries.filter { $0 != language }
                if on { list.append(language) }
                store.settings.dictionaries = Language.allCases.filter(list.contains)
            })
    }

    /// The usual choices, plus a value set by hand in config.json.
    static func forgetChoices(including current: Int) -> [Int] {
        Array(Set([0, 5, 15, 30, 60, current])).sorted { ($0 == 0 ? Int.max : $0) < ($1 == 0 ? Int.max : $1) }
    }

    private func applyHotkey() {
        guard Hotkey(string: hotkeyText) != nil else { return }
        store.settings.hotkey = hotkeyText
    }
}
