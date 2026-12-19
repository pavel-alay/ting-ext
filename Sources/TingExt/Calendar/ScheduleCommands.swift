// What the Calendar footer and gear menu offer. Every key the panel takes is in one of them; a click does
// what the key does now.
import AppKit
import BobukCore
import CalendarCore

@MainActor
struct ScheduleCommands {
    let model: ScheduleModel
    let onAction: (ScheduleKeyAction) -> Void
    let onRefresh: () -> Void
    let onClose: () -> Void
    let onZoom: (Int) -> Void

    private var browser: ScheduleBrowser { model.browser }
    private var mode: ScheduleViewMode { model.mode }
    private var inGrid: Bool { (mode == .month || mode == .year) && !browser.paneFocused }
    private var inPane: Bool { (mode == .month || mode == .year) && browser.paneFocused }

    // MARK: Footer

    var hints: [FooterHint] {
        let hide = FooterHint("H", browser.eventsHidden ? "show events" : "hide events") { onAction(.toggleHidden) }
        guard !browser.eventsHidden else { return [hide] }
        var list: [FooterHint?] = []
        switch mode {
        case .day:
            list = [.init("↩", "join") { key(VirtualKey.returnKey) }, open, .init("tab", "event") { key(VirtualKey.tab) }]
        case .week:
            list = [details, .init("↩", "join") { key(VirtualKey.returnKey) }, open,
                    .init("tab", "event") { key(VirtualKey.tab) }]
        case .month, .year:
            if inPane {
                list = [details, .init("↩", "join") { key(VirtualKey.returnKey) }, open,
                        .init("tab", mode == .month ? "month" : "year") { key(VirtualKey.tab) }]
            } else {
                list = [.init("space", browser.paneShown ? "hide day" : "show day") { key(VirtualKey.space) },
                        .init("↩", "events") { key(VirtualKey.returnKey) }, .init("tab", "day") { key(VirtualKey.tab) }]
            }
        }
        return list.compactMap { $0 } + [hide]
    }

    private var details: FooterHint {
        .init("space", browser.detailsShown ? "hide details" : "details") { key(VirtualKey.space) }
    }

    /// Only with an event to open.
    private var open: FooterHint? {
        guard model.joinTarget != nil else { return nil }
        return .init("⌘O", "open") { onAction(.openEvent) }
    }

    // MARK: Gear menu

    var menuSections: [[FooterMenuItem]] {
        [navigation, events, views, [
            item("Refresh", "r") { onRefresh() },
            item("Bigger Text", "+") { onZoom(1) },
            item("Smaller Text", "-") { onZoom(-1) },
            item("Actual Size", "0") { onZoom(0) },
            item("Close", "\u{1b}", []) { onClose() },
        ]]
    }

    /// One line per unit: ⌘ covers the view's own period, so ← →, ⌥ or ⇧ are left out where they repeat it.
    private var navigation: [FooterMenuItem] {
        guard !inPane else { return [item("Today", "t", []) { onAction(.today) }] }
        var list = pair("Day", []) { .day($0) }
        if mode != .day {
            let unit = mode == .week ? "Week" : (mode == .month ? "Month" : "Year")
            list += pair(unit, .command) { ScheduleKeys.period(mode: mode, sign: $0) }
        }
        if mode != .month { list += pair("Month", .option) { .month($0) } }
        if mode != .year { list += pair("Year", .shift) { .year($0) } }
        if mode == .year {
            list += [item("Previous 3 Months", arrow(NSUpArrowFunctionKey), .option) { onAction(.move(.month(-3))) },
                     item("Next 3 Months", arrow(NSDownArrowFunctionKey), .option) { onAction(.move(.month(3))) }]
        }
        return list + [item("Today", "t", []) { onAction(.today) }]
    }

    private var events: [FooterMenuItem] {
        guard !browser.eventsHidden else { return [] }
        if inGrid {
            return [item("Previous Week", arrow(NSUpArrowFunctionKey), []) { onAction(.move(.week(-1))) },
                    item("Next Week", arrow(NSDownArrowFunctionKey), []) { onAction(.move(.week(1))) }]
        }
        var list = [item("Previous Event", arrow(NSUpArrowFunctionKey), []) { onAction(.moveEvent(-1)) },
                    item("Next Event", arrow(NSDownArrowFunctionKey), []) { onAction(.moveEvent(1)) }]
        if mode == .day || mode == .week {
            list.append(item("Previous Event, Wrapping", "\t", .shift) { onAction(.focusEvent(-1)) })
        }
        if mode == .day {
            list += [item("8 Events Up", arrow(NSPageUpFunctionKey), []) { onAction(.moveEvent(-8)) },
                     item("8 Events Down", arrow(NSPageDownFunctionKey), []) { onAction(.moveEvent(8)) }]
        }
        if mode == .week {
            list.append(item(browser.allDayExpanded ? "Fewer All-Day Events" : "All All-Day Events", "a", []) {
                onAction(.toggleAllDay)
            })
        }
        return list
    }

    private var views: [FooterMenuItem] {
        ScheduleViewMode.allCases.filter { $0 != mode }.map { view in
            item("\(view.title) View", view.rawValue, []) { onAction(.switchMode(view)) }
        }
    }

    private func pair(_ unit: String, _ modifiers: NSEvent.ModifierFlags,
                      step: @escaping (Int) -> ScheduleStep) -> [FooterMenuItem] {
        [item("Previous \(unit)", arrow(NSLeftArrowFunctionKey), modifiers) { onAction(.move(step(-1))) },
         item("Next \(unit)", arrow(NSRightArrowFunctionKey), modifiers) { onAction(.move(step(1))) }]
    }

    private func item(_ title: String, _ key: String, _ modifiers: NSEvent.ModifierFlags = .command,
                      perform: @escaping () -> Void) -> FooterMenuItem {
        FooterMenuItem(title: title, key: key, modifiers: modifiers, perform: perform)
    }

    private func arrow(_ code: Int) -> String { String(UnicodeScalar(UInt16(code)).map(Character.init) ?? " ") }

    /// A hint's click does what its key does now.
    private func key(_ keyCode: UInt16) {
        let action = ScheduleKeys.action(keyCode: keyCode, latin: nil, modifiers: [], composing: false, mode: mode,
                                         paneFocused: browser.paneFocused,
                                         hasFocusedEvent: browser.focusedEventID != nil)
        if let action { onAction(action) }
    }
}
