// Confetti: a fullscreen burst over every screen, no panel. Settings tunes it and previews it.
import AppCore
import SwiftUI

@MainActor
final class ConfettiExtension: PlaygroundExtension {
    let id = "confetti"
    let title = "Confetti"
    let symbol = "party.popper"
    let hotkeyDisplay: String? = nil

    let config: ConfigStore
    private let burst = ConfettiShow()

    init(config: ConfigStore) {
        self.config = config
    }

    func start() {}
    func toggle() { fire() }
    func show() { fire() }
    func open(options: [String: String]) { fire() }

    func fire() { burst.fire(config.config.confetti) }

    func settingsView() -> AnyView {
        AnyView(ConfettiSettingsView(ext: self, config: config))
    }
}
