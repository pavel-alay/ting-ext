// The panels' shortcut footer: each hint with a `perform` works like its key on a click, and
// a gear opens a menu with Settings and Quit. BobukKit's ShortcutFooter only shows hints.
import AppKit
import BobukUI
import SwiftUI

struct FooterHint: Identifiable {
    let keys: String
    let action: String
    /// Nil: a label only (arrow pairs, whose one click could not say which way).
    var perform: (() -> Void)?
    var id: String { keys + action }

    init(_ keys: String, _ action: String, perform: (() -> Void)? = nil) {
        self.keys = keys
        self.action = action
        self.perform = perform
    }
}

/// A panel command in the gear menu, above Settings.
struct FooterMenuItem {
    let title: String
    /// The key it shows, as NSMenuItem takes it, with `modifiers`.
    var key = ""
    var modifiers: NSEvent.ModifierFlags = .command
    let perform: () -> Void
}

struct HintFooter: View {
    let hints: [FooterHint]
    let palette: PickerPalette
    /// Shows the trailing gear menu when set.
    var onSettings: (() -> Void)?
    /// Groups of panel commands, separated in the menu.
    var menuSections: [[FooterMenuItem]] = []
    /// The panel keeps it to open the menu with ⌘K.
    var gear = GearMenu()

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            HintFlow {
                ForEach(hints) { hint in
                    if let perform = hint.perform {
                        HintButton(hint: hint, palette: palette, action: perform)
                    } else {
                        HintLabel(hint: hint, palette: palette, highlighted: false)
                            .accessibilityElement(children: .ignore)
                            .accessibilityLabel("\(hint.keys): \(hint.action)")
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .contain)

            if let onSettings { SettingsMenuButton(palette: palette, gear: gear, sections: menuSections, onSettings: onSettings) }
        }
    }
}

private struct HintLabel: View {
    let hint: FooterHint
    let palette: PickerPalette
    let highlighted: Bool
    @Environment(\.panelTextScale) private var scale

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            Text(hint.keys).fontWeight(.medium).fixedSize()
                .foregroundStyle(Color(nsColor: palette.text))
            Text(hint.action).fixedSize(horizontal: false, vertical: true)
                .foregroundStyle(Color(nsColor: highlighted ? palette.text : palette.secondary))
        }
        .font(.system(size: PickerMetrics.footerFontSize * scale, design: .monospaced))
    }
}

/// A hint with the hover plate of a glyph button; the negative padding keeps the hints where labels would be.
private struct HintButton: View {
    let hint: FooterHint
    let palette: PickerPalette
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HintLabel(hint: hint, palette: palette, highlighted: hovering)
                .padding(.horizontal, 5).padding(.vertical, 3)
                .background(Color(nsColor: palette.text).opacity(hovering ? 0.1 : 0), in: RoundedRectangle(cornerRadius: 5))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // With macOS keyboard navigation on, AppKit would focus a hint and ring it; the panel handles keys itself.
        .focusable(false)
        .padding(.horizontal, -5).padding(.vertical, -3)
        .onHover { hovering = $0 }
        .accessibilityLabel("\(hint.keys): \(hint.action)")
    }
}

/// The gear's menu: Settings (⌘, opens it directly), Quit and the panel's own commands. The panel opens it with ⌘K.
@MainActor @Observable final class GearMenu {
    /// The gear draws pressed while its menu is open, however it was opened.
    fileprivate(set) var isOpen = false
    @ObservationIgnored fileprivate weak var anchor: NSView?
    @ObservationIgnored fileprivate var sections: [[FooterMenuItem]] = []
    @ObservationIgnored fileprivate var onSettings: () -> Void = {}

    /// Opens under the gear; does nothing while the gear is not on screen.
    func show() {
        guard !isOpen, let view = anchor, view.window?.isVisible == true else { return }
        let menu = NSMenu()
        for section in sections where !section.isEmpty {
            for item in section {
                let menuItem = ClosureMenuItem(title: item.title, keyEquivalent: item.key, action: item.perform)
                menuItem.keyEquivalentModifierMask = item.modifiers
                menu.addItem(menuItem)
            }
            menu.addItem(.separator())
        }
        let settings = ClosureMenuItem(title: "Settings…", keyEquivalent: ",", action: onSettings)
        settings.keyEquivalentModifierMask = .command
        menu.addItem(settings)
        menu.addItem(.separator())
        // No ⌘Q shown: the panels swallow ⌘Q.
        menu.addItem(ClosureMenuItem(title: "Quit Ting Ext", keyEquivalent: "") { NSApp.terminate(nil) })
        // ⌘K again closes the menu: while it is open the menu, not the panel, gets the keys.
        let close = ClosureMenuItem(title: "Close Menu", keyEquivalent: "k") {}
        close.keyEquivalentModifierMask = .command
        close.isHidden = true
        close.allowsKeyEquivalentWhenHidden = true
        menu.addItem(close)
        isOpen = true
        // On the next turn, so the pressed gear is drawn before the menu's tracking loop starts.
        DispatchQueue.main.async { [self] in
            menu.popUp(positioning: nil, at: NSPoint(x: 0, y: view.isFlipped ? view.bounds.maxY + 4 : -4), in: view)
            isOpen = false
        }
    }
}

private struct SettingsMenuButton: View {
    let palette: PickerPalette
    let gear: GearMenu
    let sections: [[FooterMenuItem]]
    let onSettings: () -> Void
    @Environment(\.panelTextScale) private var scale

    var body: some View {
        GlyphButton(.settings, label: "Settings and Quit", help: "Settings and Quit · ⌘K", palette: palette,
                    width: 22, height: 22, glyphSize: 13, action: gear.show)
            .focusable(false)
            // Pressed while the menu is open: the hover plate and the ink glyph, as under the pointer.
            .overlay {
                if gear.isOpen {
                    GlyphImage(.settings, size: 13 * scale)
                        .foregroundStyle(Color(nsColor: palette.text))
                        .frame(width: 22 * scale, height: 22 * scale)
                        .background(Color(nsColor: palette.text).opacity(0.1), in: RoundedRectangle(cornerRadius: 5))
                        .background(Color(nsColor: palette.surface), in: RoundedRectangle(cornerRadius: 5))
                        .allowsHitTesting(false)
                }
            }
            .background(GearAnchor(gear: gear, sections: sections, onSettings: onSettings))
    }
}

/// Hands the gear's view and the latest items to `GearMenu` on every render.
private struct GearAnchor: NSViewRepresentable {
    let gear: GearMenu
    let sections: [[FooterMenuItem]]
    let onSettings: () -> Void

    func makeNSView(context: Context) -> NSView { PassThroughView() }
    func updateNSView(_ view: NSView, context: Context) {
        gear.anchor = view
        gear.sections = sections
        gear.onSettings = onSettings
    }

    final class PassThroughView: NSView {
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

private final class ClosureMenuItem: NSMenuItem {
    private let handler: () -> Void

    init(title: String, keyEquivalent: String, action handler: @escaping () -> Void) {
        self.handler = handler
        super.init(title: title, action: #selector(run), keyEquivalent: keyEquivalent)
        target = self
    }

    @available(*, unavailable) required init(coder: NSCoder) { fatalError() }

    @objc private func run() { handler() }
}

/// Complete hints wrap onto another line, as in ShortcutFooter.
private struct HintFlow: Layout {
    private func frames(width: CGFloat?, subviews: Subviews) -> [CGRect] {
        var x: CGFloat = 0
        var y: CGFloat = 0
        var lineHeight: CGFloat = 0
        let limit = width ?? .infinity
        return subviews.map { view in
            let ideal = view.sizeThatFits(.unspecified)
            let size = limit.isFinite
                ? view.sizeThatFits(ProposedViewSize(width: min(ideal.width, max(0, limit)), height: nil)) : ideal
            if x > 0 && x + size.width > limit {
                x = 0
                y += lineHeight + PickerMetrics.footerLineSpacing
                lineHeight = 0
            }
            let frame = CGRect(origin: CGPoint(x: x, y: y), size: size)
            x += size.width + PickerMetrics.footerSpacing
            lineHeight = max(lineHeight, size.height)
            return frame
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(width: proposal.width, subviews: subviews)
        return CGSize(width: proposal.width.flatMap { $0.isFinite ? $0 : nil } ?? frames.map(\.maxX).max() ?? 0,
                      height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let frames = frames(width: bounds.width, subviews: subviews)
        for (view, frame) in zip(subviews, frames) {
            view.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                       anchor: .topLeading, proposal: ProposedViewSize(frame.size))
        }
    }
}
