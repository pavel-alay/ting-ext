// Moving a panel: drag any empty part of it. Where it was left is kept per panel and used on the next open,
// as long as that spot is still on a screen. A double-click on an empty part puts it back in its default place.
import AppKit
import SwiftUI

/// Put behind a panel's content: clicks that no control takes start a window drag.
struct PanelDragArea: NSViewRepresentable {
    let key: String

    func makeNSView(context: Context) -> DragView { DragView(key: key) }
    func updateNSView(_ view: DragView, context: Context) {}

    final class DragView: NSView {
        private let key: String
        init(key: String) {
            self.key = key
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { nil }

        override func mouseDown(with event: NSEvent) {
            guard let window else { return }
            if event.clickCount == 2 { return PanelPosition.reset(key: key, window: window) }
            // Each move is saved by PanelPosition.watch, which the panel's owner sets up.
            window.performDrag(with: event)
        }
    }
}

@MainActor
enum PanelPosition {
    private static var observers: [String: NSObjectProtocol] = [:]
    private static var resetters: [String: () -> Void] = [:]
    /// Set while a reset moves the panel: the button of the double-click is still down, and those moves are not
    /// the person's.
    private static var isResetting = false

    /// Saves each move of the window made while the mouse button is down, i.e. by the person: a drag by an empty
    /// area, by a title bar, or a resize from the left or top edge. Call once, when the panel is made.
    /// `reset` moves the panel to its default place; a double-click calls it after forgetting the saved spot.
    static func watch(_ window: NSWindow, key: String, reset: @escaping () -> Void) {
        resetters[key] = reset
        if let old = observers[key] { NotificationCenter.default.removeObserver(old) }
        observers[key] = NotificationCenter.default.addObserver(
            forName: NSWindow.didMoveNotification, object: window, queue: .main) { note in
                MainActor.assumeIsolated {
                    guard !isResetting, NSEvent.pressedMouseButtons & 1 != 0, let window = note.object as? NSWindow else { return }
                    save(window.frame, key: key)
                }
            }
    }

    /// Forgets the saved spot and slides the panel to its default place, so the eye can follow it.
    /// The pointer stays where it is.
    static func reset(key: String, window: NSWindow) {
        UserDefaults.standard.removeObject(forKey: defaultsKey(key))
        isResetting = true
        defer { isResetting = false }
        let from = window.frame
        resetters[key]?()
        let to = window.frame
        guard to != from else { return }
        // Back to the start in the same pass, before anything is drawn, then animate to the default place.
        window.setFrame(from, display: false)
        window.setFrame(to, display: true, animate: true)
    }

    static func save(_ frame: NSRect, key: String) {
        UserDefaults.standard.set([Double(frame.minX), Double(frame.maxY)], forKey: defaultsKey(key))
    }

    /// The saved top-left corner, when a panel of `size` placed there still has its top strip on a screen.
    static func topLeft(key: String, size: NSSize) -> NSPoint? {
        guard let pair = UserDefaults.standard.array(forKey: defaultsKey(key)) as? [Double], pair.count == 2 else { return nil }
        let point = NSPoint(x: pair[0], y: pair[1])
        let strip = NSRect(x: point.x, y: point.y - 24, width: min(size.width, 120), height: 24)
        return NSScreen.screens.contains { $0.visibleFrame.intersects(strip) } ? point : nil
    }

    /// The saved frame for `size`, clamped so the panel fits its screen; nil for the default placement.
    static func frame(key: String, size: NSSize) -> NSRect? {
        guard let point = topLeft(key: key, size: size) else { return nil }
        var frame = NSRect(x: point.x, y: point.y - size.height, width: size.width, height: size.height)
        guard let area = NSScreen.screens.first(where: { $0.visibleFrame.contains(NSPoint(x: frame.minX + 1, y: point.y - 1)) })?
            .visibleFrame ?? NSScreen.main?.visibleFrame else { return frame }
        frame.origin.x = min(max(frame.minX, area.minX), area.maxX - frame.width)
        frame.origin.y = max(min(frame.minY, area.maxY - frame.height), area.minY)
        return frame
    }

    private static func defaultsKey(_ key: String) -> String { "panelTopLeft.\(key)" }
}
