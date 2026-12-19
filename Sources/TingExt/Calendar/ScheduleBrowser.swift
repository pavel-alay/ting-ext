import Foundation
import Observation
import CalendarCore

/// Browsing state of the Calendar panel beyond today's list: the shared cursor date, the focused event of the
/// cursor day, and the events the week, month and year views draw. Today's seven-day load (and the Selecta
/// glance built from it) stays in `ScheduleModel`.
@MainActor
@Observable
final class ScheduleBrowser {
    private(set) var cursor: ScheduleCursor
    private(set) var focusedEventID: String?
    private(set) var detailsShown = false
    /// The day pane beside the Month and Year grids; Space in the grid shows or hides it. Year opens
    /// without it; Month keeps its choice while Ting runs.
    private(set) var monthPaneShown = true
    private(set) var yearPaneShown = false
    var paneShown: Bool {
        switch mode {
        case .month: monthPaneShown
        case .year: yearPaneShown
        case .day, .week: false
        }
    }
    /// Month and Year: Tab gave the keys to the day pane, where ↑↓ step through the cursor day's events.
    private(set) var paneFocused = false
    /// H: no event shows in any view, for sharing the screen. Kept until H again, across launches.
    private(set) var eventsHidden = false
    /// A in Week: every all-day row instead of two and "+N"; collapsed again on open.
    private(set) var allDayExpanded = false
    /// The Month view's six-week window: scrolled a week at a time as the cursor steps past it, aligned to
    /// the cursor's month after a jump, a view switch or today.
    private(set) var monthTop: Date
    /// The Year view's twelve months: scrolled a quarter at a time as the cursor steps past them, January
    /// to December after a year jump, a view switch or today.
    private(set) var yearTop: Date
    /// The window whose events are loaded (without meeting links), and those events. Until the current
    /// window loads, its days that overlap this one keep showing these.
    private(set) var gridTop: Date?
    private(set) var gridEvents: [ScheduleEvent] = []
    /// Events with meeting links for `detailRange`: the Day list from a date other than today, the week,
    /// or the cursor day of the month and year panes.
    private(set) var detailEvents: [ScheduleEvent] = []
    private(set) var detailRange: Range<Date>?
    /// The range `detailEvents` came from. Unlike `detailRange` it survives `invalidate()`, so the Day list
    /// keeps showing the days before the cursor while a calendar change reloads them.
    private(set) var listedRange: Range<Date>?
    /// Days the Day list shows before the cursor day, to scroll back to.
    static let dayListBack = 7

    @ObservationIgnored let calendar: Calendar
    @ObservationIgnored private let service: any ScheduleServing
    @ObservationIgnored private var cache = ScheduleMonthCache<[ScheduleEvent]>(capacity: 7)
    @ObservationIgnored private var serial = 0
    @ObservationIgnored private var revision = 0
    /// Where the last view is kept between openings and launches; nil keeps it in memory only (tests).
    @ObservationIgnored private let modeDefaults: UserDefaults?
    static let modeKey = "scheduleViewMode"
    static let hiddenKey = "scheduleEventsHidden"

    init(service: any ScheduleServing, now: Date = Date(), calendar: Calendar = .autoupdatingCurrent,
         modeDefaults: UserDefaults? = nil) {
        self.service = service
        self.calendar = calendar
        self.modeDefaults = modeDefaults
        let saved = modeDefaults?.string(forKey: Self.modeKey).flatMap(ScheduleViewMode.init(rawValue:))
        cursor = ScheduleCursor(date: now, mode: saved ?? .day, calendar: calendar)
        monthTop = ScheduleDates.monthWindowTop(aligning: now, calendar: calendar)
        yearTop = ScheduleDates.yearWindowTop(aligning: now, calendar: calendar)
        eventsHidden = modeDefaults?.bool(forKey: Self.hiddenKey) ?? false
    }

    var mode: ScheduleViewMode { cursor.mode }
    var cachedMonths: [Date] { cache.months }

    func isToday(_ now: Date) -> Bool { calendar.isDate(cursor.date, inSameDayAs: now) }

    /// What the views draw: the events, or with H their masked copies, `label` in place of each title.
    func display(_ events: [ScheduleEvent], label: (ScheduleEvent) -> String) -> [ScheduleEvent] {
        eventsHidden ? events.map { $0.masked(label($0)) } : events
    }

    /// The cursor day's events in planner order. Before its own load finishes, the grid's copy stands in.
    func cursorDayEvents(now: Date) -> [ScheduleEvent] {
        let source = detailRange?.contains(cursor.date) == true ? detailEvents : gridEvents
        return dayEvents(source, now: now)
    }

    /// The focused event with its meeting link, once the cursor day is loaded.
    func focusedEvent(now: Date) -> ScheduleEvent? {
        guard let focusedEventID, detailRange?.contains(cursor.date) == true else { return nil }
        // With H its details show no more than the masked block does.
        return dayEvents(detailEvents, now: now).first { $0.id == focusedEventID }.map { eventsHidden ? $0.masked("Busy") : $0 }
    }

    /// Back to today in the last view, as the panel opens.
    func reset(now: Date) {
        cursor = ScheduleCursor(date: now, mode: cursor.mode, calendar: calendar)
        alignWindows()
        focusedEventID = nil
        detailsShown = false
        yearPaneShown = false
        allDayExpanded = false
    }

    /// Calendar data changed: nothing loaded so far may be shown as current.
    func invalidate() {
        revision += 1
        cache.invalidate()
        detailRange = nil
    }

    // MARK: Actions

    func switchMode(_ mode: ScheduleViewMode) {
        guard mode != cursor.mode else { return }
        cursor.mode = mode
        alignWindows()
        modeDefaults?.set(mode.rawValue, forKey: Self.modeKey)
        clearFocus()
    }

    func toggleHidden() {
        eventsHidden.toggle()
        modeDefaults?.set(eventsHidden, forKey: Self.hiddenKey)
        clearFocus()
    }

    func toggleAllDay() { allDayExpanded.toggle() }

    /// ↩ in the Month and Year grids: the pane (shown if hidden) takes the keys on the first event.
    /// A loaded day without events changes nothing.
    func enterPane(now: Date) {
        guard (mode == .month || mode == .year), !paneFocused else { return }
        let loaded = paneShown && detailRange?.contains(cursor.date) == true
        if loaded && cursorDayEvents(now: now).isEmpty { return }
        togglePane(now: now)
    }

    func move(_ step: ScheduleStep) {
        cursor = cursor.moved(step, calendar: calendar)
        switch step {
        case .day, .week: monthTop = ScheduleDates.monthWindowTop(monthTop, showing: cursor.date, calendar: calendar)
        case .month, .year: monthTop = ScheduleDates.monthWindowTop(aligning: cursor.date, calendar: calendar)
        }
        switch step {
        case .day, .week, .month: yearTop = ScheduleDates.yearWindowTop(yearTop, showing: cursor.date, calendar: calendar)
        case .year: yearTop = ScheduleDates.yearWindowTop(aligning: cursor.date, calendar: calendar)
        }
        clearFocus()
    }

    func goToToday(_ now: Date) {
        cursor = ScheduleCursor(date: now, mode: cursor.mode, calendar: calendar)
        alignWindows()
        clearFocus()
    }

    /// Month and Year windows back to the cursor's month and year.
    private func alignWindows() {
        monthTop = ScheduleDates.monthWindowTop(aligning: cursor.date, calendar: calendar)
        yearTop = ScheduleDates.yearWindowTop(aligning: cursor.date, calendar: calendar)
    }

    /// Tab and ⇧Tab in Week wrap around the cursor day's events.
    func focusEvent(_ delta: Int, now: Date) {
        let events = cursorDayEvents(now: now)
        guard !events.isEmpty else { return }
        guard let current = events.firstIndex(where: { $0.id == focusedEventID }) else {
            focusedEventID = (delta >= 0 ? events.first : events.last)?.id
            return
        }
        focusedEventID = events[(current + delta % events.count + events.count) % events.count].id
    }

    /// Tab in Month and Year: the keys go to the day pane (shown if hidden), on its first event;
    /// the next Tab gives them back to the grid.
    func togglePane(now: Date) {
        guard mode == .month || mode == .year else { return }
        if paneFocused { return clearFocus() }
        setPaneShown(true)
        paneFocused = true
        focusedEventID = cursorDayEvents(now: now).first?.id
    }

    /// A click on an event of the cursor day; in Month and Year the keys go to the pane with it.
    func focus(_ eventID: String) {
        if mode == .month || mode == .year { paneFocused = true }
        guard eventID != focusedEventID else { return }
        focusedEventID = eventID
    }

    /// ↑↓ in Week: next or previous event of the cursor day, stopping at the ends.
    func stepEvent(_ delta: Int, now: Date) {
        let events = cursorDayEvents(now: now)
        guard !events.isEmpty else { return }
        let current = events.firstIndex { $0.id == focusedEventID } ?? (delta >= 0 ? -1 : events.count)
        focusedEventID = events[min(max(current + delta, 0), events.count - 1)].id
    }

    /// Space: in the Month and Year grids the day pane; in Week and the pane the focused event's details
    /// (focusing the first event when none is).
    func toggleDetails(now: Date) {
        switch mode {
        case .day:
            return
        case .month where !paneFocused, .year where !paneFocused:
            setPaneShown(!paneShown)
            if !paneShown { clearFocus() }
        case .week, .month, .year:
            if detailsShown {
                detailsShown = false
                return
            }
            if focusedEventID == nil { focusedEventID = cursorDayEvents(now: now).first?.id }
            detailsShown = focusedEventID != nil
        }
    }

    private func setPaneShown(_ shown: Bool) {
        switch mode {
        case .month: monthPaneShown = shown
        case .year: yearPaneShown = shown
        case .day, .week: break
        }
    }

    private func clearFocus() {
        focusedEventID = nil
        detailsShown = false
        paneFocused = false
    }

    // MARK: Loading

    /// The range of full events the current view needs; nil when it needs none.
    func neededDetailRange(now: Date) -> Range<Date>? {
        let day = cursor.date
        switch mode {
        case .day:
            return dayListRange
        case .week:
            let week = ScheduleDates.week(containing: day, calendar: calendar)
            return week.first.flatMap { days(from: $0, count: week.count) }
        case .month, .year:
            return paneShown ? days(from: day, count: 1) : nil
        }
    }

    /// Loads what the current view draws; a later call or `invalidate()` drops a result still on its way.
    func load(calendarIDs: [String]?, meetingHosts: [ScheduleMeetingHost], now: Date) async {
        serial += 1
        let serial = serial
        let revision = revision
        if mode == .month {
            let top = monthTop
            if let events = await windowEvents(top, calendarIDs: calendarIDs, revision: revision) {
                guard serial == self.serial else { return }
                gridTop = top
                gridEvents = events
            }
        }
        if let range = neededDetailRange(now: now), range != detailRange,
           let data = try? await service.load(from: range.lowerBound, to: range.upperBound,
                                              calendarIDs: calendarIDs, meetingHosts: meetingHosts) {
            guard serial == self.serial, revision == self.revision else { return }
            detailEvents = data.events
            detailRange = range
            listedRange = range
            let dayEvents = cursorDayEvents(now: now)
            if let focusedEventID, !dayEvents.contains(where: { $0.id == focusedEventID }) {
                self.focusedEventID = nil
                detailsShown = false
            }
            // Tab into a pane before its day loaded (Year): focus its first event once it is there.
            if paneFocused && self.focusedEventID == nil {
                self.focusedEventID = dayEvents.first?.id
            }
        }
        guard mode == .month, serial == self.serial else { return }
        // Neighbours next, so a week's scroll and ⌥←→ show their events at once.
        let top = monthTop
        let neighbours = [calendar.date(byAdding: .day, value: 7, to: top), calendar.date(byAdding: .day, value: -7, to: top)]
            + [1, -1].map { step in
                calendar.date(byAdding: .month, value: step, to: cursor.date)
                    .map { ScheduleDates.monthWindowTop(aligning: $0, calendar: calendar) }
            }
        for neighbour in neighbours.compactMap({ $0 }) {
            _ = await windowEvents(neighbour, calendarIDs: calendarIDs, revision: revision)
        }
    }

    /// Summary events of the Month window starting at `top`, cached by that date.
    private func windowEvents(_ top: Date, calendarIDs: [String]?, revision: Int) async -> [ScheduleEvent]? {
        if let cached = cache.value(for: top) { return cached }
        let grid = ScheduleDates.monthWindow(from: top, calendar: calendar)
        guard let first = grid.first, let range = days(from: first, count: grid.count),
              let data = try? await service.loadSummary(from: range.lowerBound, to: range.upperBound,
                                                        calendarIDs: calendarIDs),
              revision == self.revision else { return nil }
        cache.store(data.events, for: top)
        return data.events
    }

    /// The Day list's days: a week before the cursor day, then the week from it.
    var dayListRange: Range<Date>? {
        calendar.date(byAdding: .day, value: -Self.dayListBack, to: cursor.date)
            .flatMap { days(from: $0, count: Self.dayListBack + SchedulePlanner.defaultDayCount) }
    }

    private func days(from start: Date, count: Int) -> Range<Date>? {
        calendar.date(byAdding: .day, value: count, to: start).map { start..<$0 }
    }

    private func dayEvents(_ events: [ScheduleEvent], now: Date) -> [ScheduleEvent] {
        SchedulePlanner.plan(events: events, now: now, calendar: calendar, dayCount: 1, start: cursor.date)
            .days.first?.events ?? []
    }
}

extension ScheduleEvent {
    /// H, for sharing the screen: the event as a plain block in one colour with `title` in place of its own,
    /// and nothing else of it (calendar, place, meeting, reply, travel).
    func masked(_ title: String) -> ScheduleEvent {
        var copy = self
        copy.title = title
        copy.calendarTitle = ""
        copy.calendarColorHex = "8E8E93"
        copy.location = nil
        copy.meeting = nil
        copy.rsvp = nil
        copy.travelTime = 0
        return copy
    }
}
