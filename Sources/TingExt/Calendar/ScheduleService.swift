import AppKit
import EventKit
import Foundation
import Observation
import CalendarCore

protocol ScheduleServing: Sendable {
    var mayUseCachedEvents: Bool { get }
    func load(from start: Date, to end: Date, calendarIDs: [String]?, meetingHosts: [ScheduleMeetingHost]) async throws -> ScheduleData
    func requestAccess() async throws -> ScheduleAccess
    /// Events for the month and year grids: no meeting-link search through locations and notes.
    func loadSummary(from start: Date, to end: Date, calendarIDs: [String]?) async throws -> ScheduleData
}

extension ScheduleServing {
    var mayUseCachedEvents: Bool { true }
    func load(from start: Date, to end: Date, calendarIDs: [String]?) async throws -> ScheduleData {
        try await load(from: start, to: end, calendarIDs: calendarIDs, meetingHosts: [])
    }
    func loadSummary(from start: Date, to end: Date, calendarIDs: [String]?) async throws -> ScheduleData {
        try await load(from: start, to: end, calendarIDs: calendarIDs, meetingHosts: [])
    }
}

actor EventKitScheduleService: ScheduleServing {
    private let store = EKEventStore()

    nonisolated var mayUseCachedEvents: Bool { Self.access().canRead }

    func requestAccess() async throws -> ScheduleAccess {
        _ = try await store.requestFullAccessToEvents()
        return Self.access()
    }

    func load(from start: Date, to end: Date, calendarIDs: [String]?, meetingHosts: [ScheduleMeetingHost]) async throws -> ScheduleData {
        load(from: start, to: end, calendarIDs: calendarIDs, meetingHosts: meetingHosts, detectMeetings: true)
    }

    func loadSummary(from start: Date, to end: Date, calendarIDs: [String]?) async throws -> ScheduleData {
        load(from: start, to: end, calendarIDs: calendarIDs, meetingHosts: [], detectMeetings: false)
    }

    private func load(from start: Date, to end: Date, calendarIDs: [String]?, meetingHosts: [ScheduleMeetingHost],
                      detectMeetings: Bool) -> ScheduleData {
        let access = Self.access()
        guard access.canRead else { return ScheduleData(access: access) }
        let eventCalendars = store.calendars(for: .event)
        let calendars = eventCalendars.map(Self.calendarInfo).sorted {
            if $0.source != $1.source { return $0.source.localizedCaseInsensitiveCompare($1.source) == .orderedAscending }
            return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
        }
        let selected: [EKCalendar]
        if let calendarIDs {
            let ids = Set(calendarIDs)
            selected = eventCalendars.filter { ids.contains($0.calendarIdentifier) }
        } else {
            selected = eventCalendars
        }
        guard !selected.isEmpty else { return ScheduleData(access: access, calendars: calendars) }
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: selected)
        let events = store.events(matching: predicate)
            .filter { $0.status != .canceled }
            .map { Self.event($0, meetingHosts: meetingHosts, detectMeetings: detectMeetings) }
        return ScheduleData(access: access, calendars: calendars, events: events)
    }

    private static func access() -> ScheduleAccess {
        switch EKEventStore.authorizationStatus(for: .event) {
        case .notDetermined: .notDetermined
        case .restricted: .restricted
        case .denied: .denied
        case .writeOnly: .writeOnly
        case .fullAccess: .fullAccess
        @unknown default: .denied
        }
    }

    private static func calendarInfo(_ calendar: EKCalendar) -> ScheduleCalendarInfo {
        ScheduleCalendarInfo(id: calendar.calendarIdentifier, title: calendar.title,
                             source: calendar.source.title, colorHex: colorHex(calendar.cgColor))
    }

    static func event(_ event: EKEvent, meetingHosts: [ScheduleMeetingHost], detectMeetings: Bool = true) -> ScheduleEvent {
        let calendar = event.calendar
        let baseID = event.eventIdentifier ?? event.calendarItemIdentifier
        let occurrence = Int(event.startDate.timeIntervalSinceReferenceDate)
        let location = event.location?.trimmingCharacters(in: .whitespacesAndNewlines)
        let meeting = detectMeetings
            ? ScheduleMeetingDetector.find(eventURL: event.url, location: location, notes: event.notes,
                                           meetingHosts: meetingHosts)
            : nil
        let participantStatus = event.attendees?.first(where: \.isCurrentUser)?.participantStatus
        let rsvp = response(for: participantStatus)
        return ScheduleEvent(
            id: "\(baseID)-\(occurrence)", calendarID: calendar?.calendarIdentifier ?? "",
            calendarTitle: calendar?.title ?? "Calendar",
            calendarColorHex: calendar.map { colorHex($0.cgColor) } ?? "888888",
            title: event.title?.trimmingCharacters(in: .whitespacesAndNewlines).nilIfEmpty ?? "Untitled event",
            location: location?.nilIfEmpty, meeting: meeting, start: event.startDate, end: event.endDate,
            isAllDay: event.isAllDay, isBusy: event.availability != .free, rsvp: rsvp,
            calendarItemID: event.calendarItemIdentifier, eventURL: event.url, isDeclined: participantStatus == .declined,
            travelTime: event.isAllDay ? 0 : travelTime(of: event))
    }

    private static let travelTimeKey = "travelTime"

    /// Calendar.app's travel time in seconds. EventKit does not publish it: read the property only where this
    /// macOS has it, so a future release without it shows no travel time instead of failing. A day at most.
    static func travelTime(of event: EKEvent) -> TimeInterval {
        guard event.responds(to: NSSelectorFromString(travelTimeKey)),
              let seconds = (event.value(forKey: travelTimeKey) as? NSNumber)?.doubleValue,
              seconds.isFinite, seconds > 0 else { return 0 }
        return min(seconds, 24 * 3_600)
    }

    static func response(for status: EKParticipantStatus?) -> ScheduleRSVP? {
        switch status {
        case .accepted: .accepted
        case .tentative: .tentative
        default: nil
        }
    }

    private static func colorHex(_ cgColor: CGColor) -> String {
        guard let color = NSColor(cgColor: cgColor)?.usingColorSpace(.sRGB) else { return "888888" }
        return String(format: "%02X%02X%02X", Int((color.redComponent * 255).rounded()),
                      Int((color.greenComponent * 255).rounded()), Int((color.blueComponent * 255).rounded()))
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Tests and offscreen previews never touch the person's Calendar database.
struct ScheduleUnavailableService: ScheduleServing {
    func load(from start: Date, to end: Date, calendarIDs: [String]?, meetingHosts: [ScheduleMeetingHost]) async throws -> ScheduleData {
        ScheduleData(access: .notDetermined)
    }

    func requestAccess() async throws -> ScheduleAccess { .denied }
}

@MainActor
@Observable
final class ScheduleModel {
    /// The panel's width less its margins: a large `textScale` widens the card only this far.
    var maxCardWidth: CGFloat = .infinity
    private(set) var access: ScheduleAccess = .notDetermined
    private(set) var calendars: [ScheduleCalendarInfo] = []
    private(set) var events: [ScheduleEvent] = []
    private(set) var isLoading = false
    private(set) var error: String?
    private(set) var now = Date()
    private(set) var isOpen = false
    /// A row ID (`ScheduleDay.rowID(for:)`), so each day's copy of a multi-day event is its own stop.
    private(set) var selectedRowID: String?
    private(set) var message: String?
    var showHeader = true
    var selectedCalendarIDs: [String]?
    var meetingHosts: [ScheduleMeetingHost] = []
    var openEventsIn = ScheduleSettings.EventApp.calendar

    @ObservationIgnored private let service: any ScheduleServing
    @ObservationIgnored private var refreshSerial = 0
    @ObservationIgnored private var loadingRange: Range<Date>?
    // A successful load can report denied access without producing a glance snapshot.
    @ObservationIgnored private var loadedRange: Range<Date>?
    @ObservationIgnored private var snapshotRange: Range<Date>?
    @ObservationIgnored private var storeRevision = 0
    @ObservationIgnored private(set) var isSnapshotStale = false

    /// Week, month and year browsing, and the Day list from another date.
    @ObservationIgnored let browser: ScheduleBrowser

    init(service: any ScheduleServing, calendar: Calendar = .autoupdatingCurrent, modeDefaults: UserDefaults? = nil) {
        self.service = service
        browser = ScheduleBrowser(service: service, calendar: calendar, modeDefaults: modeDefaults)
    }

    var plan: SchedulePlan { SchedulePlanner.plan(events: events, now: now, calendar: browser.calendar) }

    /// The Day list: a week before the cursor day, to scroll back to, then the week from it. Until that
    /// loads, today's plan or an empty list from the cursor day.
    /// With H the events are "Busy" blocks in one colour, for sharing the screen.
    var dayPlan: SchedulePlan {
        let calendar = browser.calendar
        let shown = { (events: [ScheduleEvent]) in self.browser.display(events) { _ in "Busy" } }
        if let range = browser.dayListRange, browser.listedRange == range {
            let count = calendar.dateComponents([.day], from: range.lowerBound, to: range.upperBound).day
                ?? ScheduleBrowser.dayListBack + SchedulePlanner.defaultDayCount
            return SchedulePlanner.plan(events: shown(browser.detailEvents), now: now, calendar: calendar,
                                        dayCount: count, start: range.lowerBound)
        }
        guard !browser.isToday(now) else {
            return browser.eventsHidden ? SchedulePlanner.plan(events: shown(events), now: now, calendar: calendar) : plan
        }
        return SchedulePlanner.plan(events: [], now: now, calendar: calendar, start: browser.cursor.date)
    }

    /// Event rows in the order the panel shows them.
    var navigableRows: [(id: String, event: ScheduleEvent)] {
        dayPlan.days.flatMap { day in
            day.rows.compactMap { row in
                guard case .event(let event) = row else { return nil }
                return (day.rowID(for: event), event)
            }
        }
    }

    var selectedEvent: ScheduleEvent? {
        guard let selectedRowID else { return nil }
        return navigableRows.first { $0.id == selectedRowID }?.event
    }

    var selectedEventID: String? { selectedEvent?.id }

    func configure(_ settings: ScheduleSettings) {
        openEventsIn = settings.openEventsIn
        if selectedCalendarIDs != settings.calendars || meetingHosts != settings.meetingHosts {
            invalidateGlance()
            selectedCalendarIDs = settings.calendars
            meetingHosts = settings.meetingHosts
        }
    }

    private func invalidateGlance() {
        browser.invalidate()
        loadingRange = nil
        loadedRange = nil
        snapshotRange = nil
        refreshSerial += 1
        isLoading = false
    }

    func calendarStoreDidChange() {
        // Keep the last rows for display, but do not use them for actions.
        storeRevision += 1
        isSnapshotStale = true
        browser.invalidate()
    }

    func updateNow(_ date: Date = Date()) {
        guard now != date else { return }
        now = date
        reconcileSelection()
    }

    func setOpen(_ open: Bool) {
        isOpen = open
        if open {
            browser.reset(now: now)
            message = nil
            reconcileSelection()
        }
    }

    func select(_ rowID: String) {
        guard navigableRows.contains(where: { $0.id == rowID }) else { return }
        selectedRowID = rowID
        message = nil
    }

    func selectEvent(_ eventID: String) {
        guard let row = navigableRows.first(where: { $0.event.id == eventID }) else { return }
        select(row.id)
    }

    func moveSelection(by delta: Int) {
        let rows = navigableRows
        guard !rows.isEmpty else { return }
        let current = rows.firstIndex { $0.id == selectedRowID } ?? 0
        selectedRowID = rows[min(max(current + delta, 0), rows.count - 1)].id
        message = nil
    }

    func showMessage(_ text: String) { message = text }
    func clearMessage() { if message != nil { message = nil } }

    func needsNewScheduleWindow(at date: Date, calendar: Calendar) -> Bool {
        let range = Self.scheduleWindow(at: date, calendar: calendar)
        return loadingRange != range && loadedRange != range
    }

    private static func scheduleWindow(at date: Date, calendar: Calendar) -> Range<Date> {
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: SchedulePlanner.defaultDayCount, to: start)
            ?? start.addingTimeInterval(Double(SchedulePlanner.defaultDayCount) * 86_400)
        return start..<end
    }

    func refresh(at date: Date = Date(), calendar: Calendar = .autoupdatingCurrent) async {
        refreshSerial += 1
        let serial = refreshSerial
        let revision = storeRevision
        updateNow(date)
        isLoading = true
        let range = Self.scheduleWindow(at: date, calendar: calendar)
        loadingRange = range
        defer {
            if serial == refreshSerial {
                loadingRange = nil
                isLoading = false
            }
        }
        do {
            let data = try await service.load(from: range.lowerBound, to: range.upperBound,
                                              calendarIDs: selectedCalendarIDs, meetingHosts: meetingHosts)
            guard serial == refreshSerial, revision == storeRevision, !Task.isCancelled else { return }
            loadedRange = range
            if access != data.access { access = data.access }
            if calendars != data.calendars { calendars = data.calendars }
            if events != data.events { events = data.events }
            snapshotRange = data.access.canRead ? range : nil
            isSnapshotStale = false
            reconcileSelection()
            if message != nil { message = nil }
            if error != nil { error = nil }
        } catch {
            guard serial == refreshSerial, revision == storeRevision,
                  !Task.isCancelled, !(error is CancellationError) else { return }
            let description = error.localizedDescription
            if self.error != description { self.error = description }
        }
    }

    func requestAccess() async {
        isLoading = true
        do {
            access = try await service.requestAccess()
            error = nil
            await refresh()
        } catch {
            self.error = error.localizedDescription
            isLoading = false
        }
    }

    func calendarIsSelected(_ id: String) -> Bool {
        selectedCalendarIDs.map { Set($0).contains(id) } ?? true
    }

    func reconcileSelection() {
        let rows = navigableRows
        guard !rows.isEmpty else {
            selectedRowID = nil
            return
        }
        if let selectedRowID, rows.contains(where: { $0.id == selectedRowID }) { return }
        // The cursor day's first event not over yet, else the first one after; the list's last one if none.
        let cursorDay = browser.cursor.date
        let from = browser.isToday(now) ? now : cursorDay
        selectedRowID = rows.first(where: { $0.event.end > from && $0.event.end > cursorDay })?.id ?? rows.last?.id
    }

    /// The cursor moved in Day: the selection goes to the new day once its list loads.
    func dropDaySelection() {
        if mode == .day { selectedRowID = nil }
    }
}
