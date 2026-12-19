// Translate: DeepL between English, Polish and Russian while you type.
import AppKit
import BobukCore
import BobukUI
import SwiftUI
import TranslateCore

@MainActor
final class TranslateExtension: PlaygroundExtension {
    let id = "translate"
    let title = "Translate"
    let symbol = "character.bubble"
    private static let hotkeyID: UInt32 = 1

    private let store: SettingsStore
    private let theme: ThemeStore
    private let panel: TranslatorPanel

    init(config: ConfigStore, theme: ThemeStore, openSettings: @escaping () -> Void) {
        store = SettingsStore(config: config)
        self.theme = theme
        panel = TranslatorPanel(store: store, theme: theme)
        panel.openSettings = openSettings
    }

    var hotkeyDisplay: String? {
        store.settings.hotkeyEnabled ? Hotkey(string: store.settings.hotkey)?.display : nil
    }

    func start() {
        store.onChange = { [weak self] old in self?.apply(old: old) }
        apply(old: nil)
    }

    func toggle() { panel.toggle() }
    func show() { panel.show() }

    /// `text`: fill the field, which translates it.
    func open(options: [String: String]) {
        panel.show()
        if let text = options["text"], !text.isEmpty { panel.model.text = text }
    }

    func settingsView() -> AnyView {
        AnyView(TranslateSettingsView(store: store, theme: theme))
    }

    private func apply(old: TranslateSettings?) {
        let settings = store.settings
        guard old?.hotkeyEnabled != settings.hotkeyEnabled || old?.hotkey != settings.hotkey else { return }
        AppHotkeys.set(settings.hotkeyEnabled ? settings.hotkey : nil, id: Self.hotkeyID) { [weak self] in self?.toggle() }
    }
}
