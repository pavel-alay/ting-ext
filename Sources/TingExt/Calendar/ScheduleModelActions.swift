import Foundation
import CalendarCore

/// What the controller does after a key action.
enum ScheduleActionResult: Equatable {
    case handled
    /// The view now needs data: run `ScheduleModel.loadBrowse()`.
    case load
    case join
    /// ⌘O: the event in the app Settings choose.
    case open
}

private extension ScheduleKeyAction {
    /// Actions that only act on events: nothing to do while H hides them.
    var needsEvents: Bool {
        switch self {
        case .moveEvent, .focusEvent, .togglePane, .toggleDetails, .enterPane: true
        default: false
        }
    }
}

extension ScheduleModel {
    var mode: ScheduleViewMode { browser.mode }

    /// The event ↩ joins and ⌘O opens: the selected row in Day, the focused event elsewhere.
    var joinTarget: ScheduleEvent? {
        mode == .day ? selectedEvent : browser.focusedEvent(now: now)
    }

    func apply(_ action: ScheduleKeyAction) -> ScheduleActionResult {
        clearMessage()
        switch action {
        case .join:
            return browser.eventsHidden ? .handled : .join
        case .openEvent:
            return browser.eventsHidden ? .handled : .open
        case .toggleHidden:
            browser.toggleHidden()
            return .handled
        case .toggleAllDay:
            browser.toggleAllDay()
            return .handled
        case _ where browser.eventsHidden && action.needsEvents:
            return .handled
        case .enterPane:
            let paneWasShown = browser.paneShown
            browser.enterPane(now: now)
            return browser.paneShown != paneWasShown ? .load : .handled
        case .moveEvent(let delta) where mode == .day, .focusEvent(let delta) where mode == .day:
            moveSelection(by: delta)
            return .handled
        case .moveEvent(let delta):
            browser.stepEvent(delta, now: now)
            return .handled
        case .focusEvent(let delta):
            browser.focusEvent(delta, now: now)
            return .handled
        case .togglePane:
            let paneWasShown = browser.paneShown
            browser.togglePane(now: now)
            return browser.paneShown != paneWasShown ? .load : .handled
        case .ignore:
            return .handled
        case .toggleDetails:
            let paneWasShown = browser.paneShown
            browser.toggleDetails(now: now)
            return browser.paneShown != paneWasShown ? .load : .handled
        case .switchMode(let mode):
            browser.switchMode(mode)
            dropDaySelection()
            return .load
        case .move(let step):
            browser.move(step)
            dropDaySelection()
            return .load
        case .today:
            browser.goToToday(now)
            dropDaySelection()
            return .load
        }
    }

    /// Loads what the current view draws, then keeps the Day selection on a listed row.
    func loadBrowse() async {
        guard access.canRead else { return }
        await browser.load(calendarIDs: selectedCalendarIDs, meetingHosts: meetingHosts, now: now)
        reconcileSelection()
    }
}
