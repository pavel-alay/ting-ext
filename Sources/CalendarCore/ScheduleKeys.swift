import BobukCore
import Foundation

/// What a key does in the schedule panel.
public enum ScheduleKeyAction: Equatable, Sendable {
    case switchMode(ScheduleViewMode)
    case move(ScheduleStep)
    /// Moves the selection among listed events (Day) or the cursor day's events (Week).
    case moveEvent(Int)
    /// Tab and ⇧Tab in Day and Week: next or previous event of the cursor day.
    case focusEvent(Int)
    /// Tab and ⇧Tab in Month and Year: keys move between the grid and the day pane.
    case togglePane
    /// A key that does nothing in this state; taken so it does not beep.
    case ignore
    case toggleDetails
    case today
    case join
    /// ↩ in the Month and Year grids: the keys go to the day pane, on the cursor day's first event.
    case enterPane
    /// ⌘O: the focused event in the app Settings choose.
    case openEvent
    /// H: hides every event, for sharing the screen.
    case toggleHidden
    /// A in Week: all the all-day rows, or two and "+N".
    case toggleAllDay
}

/// Modifier keys, free of AppKit so the mapping stays testable.
public struct ScheduleKeyModifiers: OptionSet, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }

    public static let command = ScheduleKeyModifiers(rawValue: 1 << 0)
    public static let shift = ScheduleKeyModifiers(rawValue: 1 << 1)
    public static let option = ScheduleKeyModifiers(rawValue: 1 << 2)
    public static let control = ScheduleKeyModifiers(rawValue: 1 << 3)
}

public enum ScheduleKeys {
    /// `latin` is the key's letter on a Latin layout (`KeyTranslator.latin`), so D W M Y T work on any layout.
    /// Returns nil for keys the panel passes on (⌘R, ⌘, ⌘K and Esc among them).
    /// ← → move a day; ⌘ the view's period, as in Calendar.app; ⌥ a month and ⇧ a year in every view.
    public static func action(keyCode: UInt16, latin: String?, modifiers: ScheduleKeyModifiers, composing: Bool,
                              mode: ScheduleViewMode, paneFocused: Bool = false,
                              hasFocusedEvent: Bool) -> ScheduleKeyAction? {
        guard !composing else { return nil }
        // In Month and Year with the day pane focused, only ↑↓ move (between the day's events).
        let inPane = paneFocused && (mode == .month || mode == .year)
        switch keyCode {
        case VirtualKey.left, VirtualKey.right:
            let sign = keyCode == VirtualKey.left ? -1 : 1
            let step: ScheduleStep
            switch modifiers {
            case []: step = .day(sign)
            case .command: step = period(mode: mode, sign: sign)
            case .option: step = .month(sign)
            case .shift: step = .year(sign)
            default: return nil
            }
            return inPane ? .ignore : .move(step)
        case VirtualKey.up, VirtualKey.down:
            let sign = keyCode == VirtualKey.up ? -1 : 1
            // ⌥↑↓ in the Year grid: a row of three months.
            if modifiers == .option && mode == .year && !inPane { return .move(.month(3 * sign)) }
            guard modifiers.isEmpty else { return nil }
            return mode == .day || mode == .week || inPane ? .moveEvent(sign) : .move(.week(sign))
        case VirtualKey.pageUp, VirtualKey.pageDown:
            guard modifiers.isEmpty, mode == .day else { return nil }
            return .moveEvent(keyCode == VirtualKey.pageUp ? -8 : 8)
        case VirtualKey.tab:
            if mode == .month || mode == .year { return modifiers.isSubset(of: .shift) ? .togglePane : nil }
            switch modifiers {
            case []: return .focusEvent(1)
            case .shift: return .focusEvent(-1)
            default: return nil
            }
        case VirtualKey.space:
            return modifiers.isEmpty ? .toggleDetails : nil
        case _ where VirtualKey.isReturn(keyCode):
            guard modifiers.isEmpty else { return nil }
            if inPane && !hasFocusedEvent { return .ignore }
            return returnAction(mode: mode, hasFocusedEvent: hasFocusedEvent)
        default:
            guard let latin = latin?.lowercased() else { return nil }
            if modifiers == .command { return commandLetter(latin) }
            guard modifiers.isEmpty else { return nil }
            switch latin {
            case "t": return .today
            case "h": return .toggleHidden
            case "a": return mode == .week ? .toggleAllDay : .ignore
            default: return ScheduleViewMode(rawValue: latin).map(ScheduleKeyAction.switchMode)
            }
        }
    }

    /// Calendar.app's ⌘T and ⌘1-4, and ⌘O.
    private static func commandLetter(_ latin: String) -> ScheduleKeyAction? {
        switch latin {
        case "t": return .today
        case "o": return .openEvent
        case "1", "2", "3", "4": return Int(latin).map { .switchMode(ScheduleViewMode.allCases[$0 - 1]) }
        default: return nil
        }
    }

    /// ⌘←→: the view's own period, as Calendar.app's Previous and Next.
    public static func period(mode: ScheduleViewMode, sign: Int) -> ScheduleStep {
        switch mode {
        case .day: .day(sign)
        case .week: .week(sign)
        case .month: .month(sign)
        case .year: .year(sign)
        }
    }

    /// ↩ joins the chosen event; in the Month and Year grids it moves the keys to the day pane.
    private static func returnAction(mode: ScheduleViewMode, hasFocusedEvent: Bool) -> ScheduleKeyAction {
        switch mode {
        case .day, .week: .join
        case .month, .year: hasFocusedEvent ? .join : .enterPane
        }
    }
}
