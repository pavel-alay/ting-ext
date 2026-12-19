// The menu bar icon, its menu (one item per extension), Settings and launch at login.
import AppCore
import AppKit
import BobukCore
import BobukSystem
import BobukUI
import SwiftUI

/// One global hotkey center for the app; each extension owns one id.
@MainActor
enum AppHotkeys {
    static let center = GlobalHotkeyCenter(signature: 0x5447_5854) // "TGXT"

    /// Replaces the extension's hotkey; nil or unparsable text leaves none.
    static func set(_ text: String?, id: UInt32, action: @escaping () -> Void) {
        center.unregister(id)
        guard let text, let hotkey = Hotkey(string: text) else { return }
        center.register(hotkey, id: id, repeats: false) { _ in action() }
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let config = ConfigStore()
    private let theme = ThemeStore.app
    private var themeObserver: NSObjectProtocol?
    private var statusItem: NSStatusItem?
    private var settingsPage: String = SettingsPage.general
    private lazy var extensions: [any PlaygroundExtension] = [
        TranslateExtension(config: config, theme: theme, openSettings: { [weak self] in self?.showSettings(page: "translate") }),
        CalendarExtension(config: config, openSettings: { [weak self] in self?.showSettings(page: "calendar") }),
        ConfettiExtension(config: config),
    ]
    private lazy var settingsWindow = HostedWindowController(
        frameName: "TingExtSettings",
        window: { [unowned self] in
            let size = ChromeMetrics.windowSize(forBody: NSSize(width: 720, height: 640))
            let win = ChromeWindow(contentRect: NSRect(origin: .zero, size: size), theme: theme, resizable: true, showsTitle: true)
            win.title = "Ting Ext Settings"
            return win
        },
        rootView: { [unowned self] in
            SettingsRoot(extensions: extensions, theme: theme, selection: settingsPage)
        })

    func applicationDidFinishLaunching(_ notification: Notification) {
        // config.json's `appearance` and `theme` drive the theme; Settings › General writes back to them.
        applyTheme()
        config.observe { [weak self] old in
            guard let self, old.appearance != self.config.config.appearance || old.theme != self.config.config.theme else { return }
            self.applyTheme()
        }
        themeObserver = NotificationCenter.default.addObserver(
            forName: ThemeStore.didChangeNotification, object: theme, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.saveTheme() }
        }
        for item in extensions { item.start() }
        makeStatusItem()
        NSApp.mainMenu = Self.editMenu()
        #if DEBUG
        // For screenshots: `TING_EXT_OPEN=ting-ext://calendar?view=week` opens a panel at launch.
        // Several links, space-separated, open a second apart.
        let links = (ProcessInfo.processInfo.environment["TING_EXT_OPEN"] ?? "").split(separator: " ")
        for (index, link) in links.enumerated() {
            guard let url = URL(string: String(link)) else { continue }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5 + Double(index)) { self.open(url) }
        }
        // `TING_EXT_SNAPSHOT=/path.png` then draws the open panel into that file and quits.
        if let path = ProcessInfo.processInfo.environment["TING_EXT_SNAPSHOT"] {
            let delay = Double(ProcessInfo.processInfo.environment["TING_EXT_SNAPSHOT_DELAY"] ?? "") ?? 3
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { Self.snapshot(to: path) }
        }
        #endif
    }

    /// Launching the app again (Finder, `open`) shows Settings.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        showSettings()
        return false
    }

    private func applyTheme() {
        let appearance = AppearanceChoice(rawValue: config.config.appearance.rawValue) ?? .system
        if theme.appearance != appearance { theme.appearance = appearance }
        if theme.palette != config.config.theme { theme.palette = config.config.theme }
    }

    private func saveTheme() {
        let appearance = AppConfig.Appearance(rawValue: theme.appearance.rawValue) ?? .system
        guard config.config.appearance != appearance || config.config.theme != theme.palette else { return }
        config.config.appearance = appearance
        config.config.theme = theme.palette
    }

    #if DEBUG
    private static func snapshot(to path: String) {
        let window = NSApp.windows.filter { $0.isVisible && $0.frame.height > 100 }
            .max { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }
        guard let window, let view = window.contentView,
              let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else {
            NSLog("snapshot: no panel"); exit(1)
        }
        if window.isOpaque {
            view.cacheDisplay(in: view.bounds, to: rep)
        } else if let layer = view.layer {
            // The confetti overlay: its layers drawn over the window background, which caching would leave out.
            let context = NSGraphicsContext(bitmapImageRep: rep)!.cgContext
            var background = CGColor.black
            NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
                background = NSColor.windowBackgroundColor.cgColor
            }
            context.setFillColor(background)
            context.fill(CGRect(origin: .zero, size: CGSize(width: rep.pixelsWide, height: rep.pixelsHigh)))
            context.scaleBy(x: CGFloat(rep.pixelsWide) / view.bounds.width, y: CGFloat(rep.pixelsHigh) / view.bounds.height)
            (layer.presentation() ?? layer).render(in: context)
        }
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
        exit(0)
    }
    #endif

    // MARK: Links

    /// `ting-ext://…` links (see `DeepLink`), e.g. from a Ting binding.
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls { open(url) }
    }

    private func open(_ url: URL) {
        guard let link = DeepLink(url) else {
            BobukLog.logger("app").error("unknown link \(url.absoluteString, privacy: .public)")
            return
        }
        switch link.target {
        case .settings(let page):
            showSettings(page: page ?? SettingsPage.general)
        case .panel(let id, let action):
            guard let ext = extensions.first(where: { $0.id == id }) else {
                BobukLog.logger("app").error("no extension \(id, privacy: .public)")
                return
            }
            if action == .toggle { ext.toggle() } else { ext.open(options: link.options) }
        }
    }

    // MARK: Menu bar

    /// Never shown (the app has no menu bar), but its key equivalents give every text field and sheet
    /// ⌘Z, ⇧⌘Z, ⌘X, ⌘C, ⌘V, ⌘A and the emoji picker while the app is active.
    private static func editMenu() -> NSMenu {
        let edit = NSMenu(title: "Edit")
        edit.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        edit.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        edit.addItem(.separator())
        edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        edit.addItem(.separator())
        let emoji = edit.addItem(withTitle: "Emoji & Symbols", action: #selector(NSApplication.orderFrontCharacterPalette(_:)), keyEquivalent: " ")
        emoji.keyEquivalentModifierMask = [.control, .command]
        let menu = NSMenu()
        let item = NSMenuItem(title: "Edit", action: nil, keyEquivalent: "")
        item.submenu = edit
        menu.addItem(item)
        return menu
    }

    private func makeStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.title = "Tx"
        // SF Pro Rounded Heavy.
        let base = NSFont.systemFont(ofSize: 13, weight: .heavy)
        item.button?.font = base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: 13) } ?? base
        item.button?.setAccessibilityLabel("Ting Ext")
        item.button?.target = self
        item.button?.action = #selector(statusClicked(_:))
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        statusItem = item
    }

    @objc private func statusClicked(_ sender: NSStatusBarButton) {
        let menu = NSMenu()
        for (index, ext) in extensions.enumerated() {
            let title = ext.hotkeyDisplay.map { "\(ext.title)    \($0)" } ?? ext.title
            let entry = NSMenuItem(title: title, action: #selector(showExtension(_:)), keyEquivalent: "")
            entry.tag = index
            entry.target = self
            entry.image = NSImage(systemSymbolName: ext.symbol, accessibilityDescription: nil)
            menu.addItem(entry)
        }
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…", action: #selector(showSettingsAction), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit Ting Ext", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem?.menu = menu
        statusItem?.button?.performClick(nil)
        statusItem?.menu = nil
    }

    @objc private func showExtension(_ sender: NSMenuItem) {
        guard extensions.indices.contains(sender.tag) else { return }
        extensions[sender.tag].show()
    }

    @objc private func showSettingsAction() { showSettings() }

    private func showSettings(page: String? = nil) {
        if let page { settingsPage = page }
        settingsWindow.show()
        NotificationCenter.default.post(name: SettingsPage.selectNotification, object: settingsPage)
        AppActivation.activate()
    }
}
