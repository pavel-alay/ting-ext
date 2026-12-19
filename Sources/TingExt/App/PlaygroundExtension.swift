// One feature of the playground: a panel with a global hotkey and a Settings page.
import AppKit
import SwiftUI

@MainActor
protocol PlaygroundExtension: AnyObject {
    /// Stable key, e.g. "translate"; also the Settings page id.
    var id: String { get }
    var title: String { get }
    /// SF Symbol for the menu and the Settings sidebar.
    var symbol: String { get }
    /// Hotkey text for the menu, e.g. "⌥⌘T"; nil when none is set.
    var hotkeyDisplay: String? { get }
    /// Called once at launch: load settings, register the hotkey.
    func start()
    func toggle()
    func show()
    /// A `ting-ext://<id>` link: show the panel and apply its options (`text`, `view`, …); unknown ones are ignored.
    func open(options: [String: String])
    func settingsView() -> AnyView
}
