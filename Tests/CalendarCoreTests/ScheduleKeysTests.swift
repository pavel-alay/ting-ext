import Foundation
import Testing
@testable import CalendarCore

@Suite struct ScheduleKeysTests {
    private func action(_ keyCode: UInt16, _ modifiers: ScheduleKeyModifiers = [], latin: String? = nil,
                        mode: ScheduleViewMode = .month, pane: Bool = false, focused: Bool = false,
                        composing: Bool = false) -> ScheduleKeyAction? {
        ScheduleKeys.action(keyCode: keyCode, latin: latin, modifiers: modifiers, composing: composing,
                            mode: mode, paneFocused: pane, hasFocusedEvent: focused)
    }

    private let letterKey: UInt16 = 2 // any non-special key code; the letter comes from `latin`

    @Test func lettersSwitchModesAndGoToToday() {
        #expect(action(letterKey, latin: "d") == .switchMode(.day))
        #expect(action(letterKey, latin: "w") == .switchMode(.week))
        #expect(action(letterKey, latin: "M") == .switchMode(.month))
        #expect(action(letterKey, latin: "y") == .switchMode(.year))
        #expect(action(letterKey, latin: "t") == .today)
        #expect(action(letterKey, latin: "h") == .toggleHidden)
        #expect(action(letterKey, latin: "a", mode: .week) == .toggleAllDay)
        #expect(action(letterKey, latin: "a", mode: .month) == .ignore)
        #expect(action(letterKey, latin: "x") == nil)
        #expect(action(letterKey, latin: nil) == nil)
    }

    @Test func lettersWithModifiersPassThrough() {
        #expect(action(letterKey, .command, latin: "r") == nil)
        #expect(action(letterKey, .command, latin: "d") == nil)
        #expect(action(letterKey, .command, latin: "k") == nil)
        #expect(action(letterKey, .shift, latin: "y") == nil)
        #expect(action(letterKey, .control, latin: "t") == nil)
    }

    @Test func commandLettersFollowCalendarApp() {
        #expect(action(letterKey, .command, latin: "t") == .today)
        #expect(action(letterKey, .command, latin: "o") == .openEvent)
        #expect(action(letterKey, .command, latin: "1") == .switchMode(.day))
        #expect(action(letterKey, .command, latin: "2") == .switchMode(.week))
        #expect(action(letterKey, .command, latin: "3") == .switchMode(.month))
        #expect(action(letterKey, .command, latin: "4") == .switchMode(.year))
        #expect(action(letterKey, .command, latin: "5") == nil)
    }

    @Test func commandArrowsMoveByTheViewsPeriod() {
        #expect(action(VirtualKey.left, [.command], mode: .day) == .move(.day(-1)))
        #expect(action(VirtualKey.right, [.command], mode: .week) == .move(.week(1)))
        #expect(action(VirtualKey.left, [.command], mode: .month) == .move(.month(-1)))
        #expect(action(VirtualKey.right, [.command], mode: .year) == .move(.year(1)))
    }

    @Test func horizontalArrowsMoveDayMonthAndYearInEveryMode() {
        for mode in ScheduleViewMode.allCases {
            #expect(action(VirtualKey.left, mode: mode) == .move(.day(-1)))
            #expect(action(VirtualKey.right, mode: mode) == .move(.day(1)))
            #expect(action(VirtualKey.left, [.option], mode: mode) == .move(.month(-1)))
            #expect(action(VirtualKey.right, [.option], mode: mode) == .move(.month(1)))
            #expect(action(VirtualKey.left, [.shift], mode: mode) == .move(.year(-1)))
            #expect(action(VirtualKey.right, [.shift], mode: mode) == .move(.year(1)))
            #expect(action(VirtualKey.right, [.command, .shift], mode: mode) == nil)
            #expect(action(VirtualKey.right, [.option, .shift], mode: mode) == nil)
        }
    }

    @Test func optionVerticalArrowsMoveAQuarterInYearOnly() {
        #expect(action(VirtualKey.up, [.option], mode: .year) == .move(.month(-3)))
        #expect(action(VirtualKey.down, [.option], mode: .year) == .move(.month(3)))
        #expect(action(VirtualKey.down, [.option], mode: .month) == nil)
    }

    @Test func verticalArrowsMoveEventsInDayAndWeekAndWeeksInGrids() {
        #expect(action(VirtualKey.up, mode: .day) == .moveEvent(-1))
        #expect(action(VirtualKey.down, mode: .week) == .moveEvent(1))
        #expect(action(VirtualKey.up, mode: .month) == .move(.week(-1)))
        #expect(action(VirtualKey.down, mode: .year) == .move(.week(1)))
        #expect(action(VirtualKey.down, [.command], mode: .month) == nil)
    }

    @Test func pageKeysJumpEventsOnlyInDay() {
        #expect(action(VirtualKey.pageDown, mode: .day) == .moveEvent(8))
        #expect(action(VirtualKey.pageUp, mode: .day) == .moveEvent(-8))
        #expect(action(VirtualKey.pageDown, mode: .month) == nil)
    }

    @Test func tabFocusesEventsAndSpaceTogglesDetails() {
        for mode in [ScheduleViewMode.day, .week] {
            #expect(action(VirtualKey.tab, mode: mode) == .focusEvent(1))
            #expect(action(VirtualKey.tab, [.shift], mode: mode) == .focusEvent(-1))
        }
        for mode in [ScheduleViewMode.month, .year] {
            #expect(action(VirtualKey.tab, mode: mode) == .togglePane)
            #expect(action(VirtualKey.tab, [.shift], mode: mode, pane: true) == .togglePane)
        }
        for mode in ScheduleViewMode.allCases {
            #expect(action(VirtualKey.space, mode: mode) == .toggleDetails)
        }
        #expect(action(VirtualKey.tab, [.control]) == nil)
        #expect(action(VirtualKey.space, [.shift]) == nil)
    }

    @Test func inTheDayPaneOnlyVerticalArrowsMove() {
        for mode in [ScheduleViewMode.month, .year] {
            #expect(action(VirtualKey.down, mode: mode, pane: true) == .moveEvent(1))
            #expect(action(VirtualKey.up, mode: mode, pane: true) == .moveEvent(-1))
            #expect(action(VirtualKey.left, mode: mode, pane: true) == .ignore)
            #expect(action(VirtualKey.right, [.command], mode: mode, pane: true) == .ignore)
            #expect(action(VirtualKey.right, [.shift], mode: mode, pane: true) == .ignore)
            #expect(action(VirtualKey.returnKey, mode: mode, pane: true) == .ignore)
            #expect(action(VirtualKey.returnKey, mode: mode, pane: true, focused: true) == .join)
        }
        // Week has no pane: a leftover flag changes nothing.
        #expect(action(VirtualKey.left, mode: .week, pane: true) == .move(.day(-1)))
    }

    @Test func returnEntersThePaneOrJoins() {
        #expect(action(VirtualKey.returnKey, mode: .day) == .join)
        #expect(action(VirtualKey.returnKey, mode: .week) == .join)
        #expect(action(VirtualKey.returnKey, mode: .month) == .enterPane)
        #expect(action(VirtualKey.returnKey, mode: .month, focused: true) == .join)
        #expect(action(VirtualKey.keypadEnter, mode: .year) == .enterPane)
        #expect(action(VirtualKey.returnKey, [.command], mode: .day) == nil)
    }

    @Test func composingPassesEverythingThrough() {
        #expect(action(VirtualKey.left, composing: true) == nil)
        #expect(action(VirtualKey.space, composing: true) == nil)
        #expect(action(letterKey, latin: "d", composing: true) == nil)
    }

    @Test func escapeIsLeftToThePanel() {
        #expect(action(VirtualKey.escape) == nil)
    }
}
