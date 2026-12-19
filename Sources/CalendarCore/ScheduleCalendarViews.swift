import Foundation

/// The Calendar views. The raw value is the key that switches to the view.
public enum ScheduleViewMode: String, CaseIterable, Sendable {
    case day = "d"
    case week = "w"
    case month = "m"
    case year = "y"

    public var title: String {
        switch self {
        case .day: "Day"
        case .week: "Week"
        case .month: "Month"
        case .year: "Year"
        }
    }

    /// The key shown beside the title.
    public var keyLabel: String { rawValue.uppercased() }
}

/// One move of the cursor date.
public enum ScheduleStep: Equatable, Sendable {
    case day(Int)
    case week(Int)
    case month(Int)
    case year(Int)
}

/// The date every view shows, shared by all views so switching keeps the place.
public struct ScheduleCursor: Equatable, Sendable {
    /// Always the start of a day.
    public private(set) var date: Date
    public var mode: ScheduleViewMode

    public init(date: Date, mode: ScheduleViewMode = .day, calendar: Calendar = .autoupdatingCurrent) {
        self.date = calendar.startOfDay(for: date)
        self.mode = mode
    }

    /// Month and year moves keep the day of the month where it exists, else take the month's last day.
    public func moved(_ step: ScheduleStep, calendar: Calendar = .autoupdatingCurrent) -> ScheduleCursor {
        let (component, value): (Calendar.Component, Int) = switch step {
        case .day(let n): (.day, n)
        case .week(let n): (.day, n * 7)
        case .month(let n): (.month, n)
        case .year(let n): (.year, n)
        }
        guard let moved = calendar.date(byAdding: component, value: value, to: date) else { return self }
        return ScheduleCursor(date: moved, mode: mode, calendar: calendar)
    }
}

/// Date grids for the week, month and year views.
public enum ScheduleDates {
    public static let defaultWorkHours = 9..<18

    /// The seven days of the week containing `date`, from the calendar's first weekday.
    public static func week(containing date: Date, calendar: Calendar = .autoupdatingCurrent) -> [Date] {
        let day = calendar.startOfDay(for: date)
        let back = (calendar.component(.weekday, from: day) - calendar.firstWeekday + 7) % 7
        guard let start = calendar.date(byAdding: .day, value: -back, to: day) else { return [day] }
        return days(from: start, count: 7, calendar: calendar)
    }

    /// Six full weeks covering the month containing `date`, padded with days of the months around it.
    public static func monthGrid(containing date: Date, calendar: Calendar = .autoupdatingCurrent) -> [Date] {
        let first = monthStart(of: date, calendar: calendar)
        guard let start = week(containing: first, calendar: calendar).first else { return [] }
        return days(from: start, count: 42, calendar: calendar)
    }

    /// Rows in the Month view's window.
    public static let monthWindowWeeks = 6

    /// The Month view's window after a jump: its top row is the week holding the 1st of `date`'s month.
    public static func monthWindowTop(aligning date: Date, calendar: Calendar = .autoupdatingCurrent) -> Date {
        week(containing: monthStart(of: date, calendar: calendar), calendar: calendar).first ?? calendar.startOfDay(for: date)
    }

    /// The window's top after the cursor stepped by days or weeks to `date`: unchanged while `date` shows,
    /// else scrolled by whole weeks so `date` sits in the top or bottom row.
    public static func monthWindowTop(_ top: Date, showing date: Date,
                                      calendar: Calendar = .autoupdatingCurrent) -> Date {
        guard let weekStart = week(containing: date, calendar: calendar).first,
              let end = calendar.date(byAdding: .day, value: monthWindowWeeks * 7, to: top) else { return top }
        if weekStart < top { return weekStart }
        if weekStart < end { return top }
        return calendar.date(byAdding: .day, value: -(monthWindowWeeks - 1) * 7, to: weekStart) ?? top
    }

    /// The window's days from `top`.
    public static func monthWindow(from top: Date, calendar: Calendar = .autoupdatingCurrent) -> [Date] {
        days(from: top, count: monthWindowWeeks * 7, calendar: calendar)
    }

    /// The Month window's title months: the month whose every day shows, if one does; else those with a
    /// week in the first five rows, so a window aligned to a month names that month alone.
    public static func monthWindowTitle(_ window: [Date], calendar: Calendar = .autoupdatingCurrent) -> [Date] {
        var counts: [Date: Int] = [:]
        for day in window { counts[monthStart(of: day, calendar: calendar), default: 0] += 1 }
        if let whole = counts.keys.sorted().first(where: { month in
            calendar.range(of: .day, in: .month, for: month)?.count == counts[month]
        }) {
            return [whole]
        }
        return titleMonths(Array(window.dropLast(7)), calendar: calendar)
    }

    /// The first days of the months that have at least `minDays` (a week) among `days`, in order; the month
    /// with the most days when none has that many.
    public static func titleMonths(_ days: [Date], minDays: Int = 7,
                                   calendar: Calendar = .autoupdatingCurrent) -> [Date] {
        var counts: [Date: Int] = [:]
        for day in days { counts[monthStart(of: day, calendar: calendar), default: 0] += 1 }
        let shown = counts.filter { $0.value >= minDays }.keys.sorted()
        if !shown.isEmpty { return shown }
        return counts.max { $0.value < $1.value }.map { [$0.key] } ?? []
    }

    /// The Year view's window after a jump: January to December of `date`'s year.
    public static func yearWindowTop(aligning date: Date, calendar: Calendar = .autoupdatingCurrent) -> Date {
        let year = calendar.component(.year, from: date)
        return calendar.date(from: DateComponents(year: year, month: 1, day: 1)) ?? monthStart(of: date, calendar: calendar)
    }

    /// The window's top after the cursor stepped by days, weeks or months to `date`: unchanged while its
    /// month shows, else scrolled by whole quarters so its quarter is the top or bottom row.
    public static func yearWindowTop(_ top: Date, showing date: Date,
                                     calendar: Calendar = .autoupdatingCurrent) -> Date {
        let month = calendar.component(.month, from: date)
        guard let quarter = calendar.date(from: DateComponents(year: calendar.component(.year, from: date),
                                                               month: (month - 1) / 3 * 3 + 1, day: 1)),
              let end = calendar.date(byAdding: .month, value: 12, to: top) else { return top }
        if quarter < top { return quarter }
        if quarter < end { return top }
        return calendar.date(byAdding: .month, value: -9, to: quarter) ?? top
    }

    /// The first days of the twelve months from `top`.
    public static func yearWindow(from top: Date, calendar: Calendar = .autoupdatingCurrent) -> [Date] {
        (0..<12).compactMap { calendar.date(byAdding: .month, value: $0, to: top) }
    }

    /// The first day of each month of the year containing `date`.
    public static func yearMonths(containing date: Date, calendar: Calendar = .autoupdatingCurrent) -> [Date] {
        let year = calendar.component(.year, from: date)
        return (1...12).compactMap { calendar.date(from: DateComponents(year: year, month: $0, day: 1)) }
    }

    public static func monthStart(of date: Date, calendar: Calendar = .autoupdatingCurrent) -> Date {
        let parts = calendar.dateComponents([.year, .month], from: date)
        return calendar.date(from: parts) ?? calendar.startOfDay(for: date)
    }

    /// Whole hours shown in the week grid: the work hours, widened to fit every timed event of `days`.
    public static func weekHours(events: [ScheduleEvent], days: [Date],
                                 calendar: Calendar = .autoupdatingCurrent) -> Range<Int> {
        var lower = defaultWorkHours.lowerBound
        var upper = defaultWorkHours.upperBound
        for day in days {
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { continue }
            for event in events where !event.isAllDay && event.end > day && event.start < next && event.end > event.start {
                let start = max(event.start, day)
                let end = min(event.end, next)
                lower = min(lower, calendar.component(.hour, from: start))
                upper = max(upper, end >= next ? 24 : ceilHour(end, calendar: calendar))
            }
        }
        return lower..<upper
    }

    private static func ceilHour(_ date: Date, calendar: Calendar) -> Int {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        let hour = parts.hour ?? 0
        return (parts.minute ?? 0) > 0 || (parts.second ?? 0) > 0 ? hour + 1 : hour
    }

    private static func days(from start: Date, count: Int, calendar: Calendar) -> [Date] {
        (0..<count).compactMap { calendar.date(byAdding: .day, value: $0, to: start) }
    }
}

/// What a month or year cell needs: how many events a day has and the colors of its first ones.
public struct ScheduleDaySummary: Equatable, Sendable {
    public static let maxColors = 5

    public var date: Date
    public var count: Int
    /// Calendar colors of the first events in planner order, at most `maxColors`.
    public var colorHexes: [String]
    /// The day's events in planner order (all-day first), for the Month view's chips.
    public var events: [ScheduleEvent]

    public init(date: Date, count: Int, colorHexes: [String], events: [ScheduleEvent] = []) {
        self.date = date
        self.count = count
        self.colorHexes = colorHexes
        self.events = events
    }
}

public enum ScheduleSummaries {
    /// One summary per day. An event counts on every day it covers; declined events do not count.
    public static func make(events: [ScheduleEvent], days: [Date],
                            calendar: Calendar = .autoupdatingCurrent) -> [ScheduleDaySummary] {
        let relevant = events.filter { !$0.isDeclined && $0.end > $0.start }.sorted(by: SchedulePlanner.eventOrder)
        return days.map { day in
            let start = calendar.startOfDay(for: day)
            guard let next = calendar.date(byAdding: .day, value: 1, to: start) else {
                return ScheduleDaySummary(date: start, count: 0, colorHexes: [])
            }
            let dayEvents = relevant.filter { $0.end > start && $0.start < next }
            return ScheduleDaySummary(date: start, count: dayEvents.count,
                                      colorHexes: dayEvents.prefix(ScheduleDaySummary.maxColors).map(\.calendarColorHex),
                                      events: dayEvents)
        }
    }
}

/// Recently loaded months, least recently used first out.
public struct ScheduleMonthCache<Value: Sendable>: Sendable {
    public let capacity: Int
    private var entries: [(month: Date, value: Value)] = []

    public init(capacity: Int = 5) {
        self.capacity = max(1, capacity)
    }

    public var months: [Date] { entries.map(\.month) }

    /// Returns the value and marks the month as most recently used.
    public mutating func value(for month: Date) -> Value? {
        guard let index = entries.firstIndex(where: { $0.month == month }) else { return nil }
        let entry = entries.remove(at: index)
        entries.append(entry)
        return entry.value
    }

    public func contains(_ month: Date) -> Bool { entries.contains { $0.month == month } }

    public mutating func store(_ value: Value, for month: Date) {
        entries.removeAll { $0.month == month }
        entries.append((month, value))
        if entries.count > capacity { entries.removeFirst(entries.count - capacity) }
    }

    public mutating func invalidate() { entries.removeAll() }
}

/// Side-by-side lanes for overlapping events in a week column.
public enum ScheduleLanes {
    public struct Placement: Equatable, Sendable {
        public var lane: Int
        public var laneCount: Int

        public init(lane: Int, laneCount: Int) {
            self.lane = lane
            self.laneCount = laneCount
        }
    }

    /// Events that overlap, directly or through others, share a group; each gets the first free lane,
    /// and every event of a group divides the width by the group's lane count. Travel time before an event
    /// takes its lane too.
    public static func assign(_ events: [ScheduleEvent]) -> [String: Placement] {
        let sorted = events.sorted { $0.busyStart == $1.busyStart ? $0.end > $1.end : $0.busyStart < $1.busyStart }
        var result: [String: Placement] = [:]
        var group: [(id: String, lane: Int)] = []
        var laneEnds: [Date] = []
        var groupEnd = Date.distantPast
        func close() {
            for member in group { result[member.id] = Placement(lane: member.lane, laneCount: laneEnds.count) }
            group = []
            laneEnds = []
        }
        for event in sorted {
            if event.busyStart >= groupEnd { close() }
            let lane = laneEnds.firstIndex { $0 <= event.busyStart } ?? laneEnds.count
            if lane == laneEnds.count { laneEnds.append(event.end) } else { laneEnds[lane] = event.end }
            group.append((event.id, lane))
            groupEnd = max(event.busyStart >= groupEnd ? event.end : groupEnd, event.end)
        }
        close()
        return result
    }
}

/// Week's all-day band: each all-day event is one bar across its days of the week.
public enum ScheduleAllDayBand {
    /// An all-day event over more than one day: a bar in Month, where a one-day event stays a chip.
    public static func isMultiDay(_ event: ScheduleEvent, calendar: Calendar) -> Bool {
        guard event.isAllDay, let next = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: event.start))
        else { return false }
        return event.end > next
    }

    /// A bar from day `first` to day `last` of the week (both included) in row `row`.
    public struct Bar: Equatable, Sendable {
        public var id: String
        public var row: Int
        public var first: Int
        public var last: Int

        public init(id: String, row: Int, first: Int, last: Int) {
            self.id = id
            self.row = row
            self.first = first
            self.last = last
        }
    }

    public struct Layout: Equatable, Sendable {
        public var bars: [Bar]
        /// Day index to the count of its events left out; shown as "+N" in the last row.
        public var more: [Int: Int]
        public var rowCount: Int

        public init(bars: [Bar], more: [Int: Int], rowCount: Int) {
            self.bars = bars
            self.more = more
            self.rowCount = rowCount
        }
    }

    /// `days` are the starts of the week's days. Events earlier in the week and longer ones take the upper rows.
    /// With more than `maxRows` rows needed, the last row shows "+N" per day instead of bars.
    public static func layout(_ events: [ScheduleEvent], days: [Date], calendar: Calendar, maxRows: Int = 2) -> Layout {
        guard let firstDay = days.first, let lastDay = days.last,
              let weekEnd = calendar.date(byAdding: .day, value: 1, to: lastDay), maxRows > 0 else {
            return Layout(bars: [], more: [:], rowCount: 0)
        }
        let spans: [Bar] = events.compactMap { event in
            guard event.isAllDay, event.end > firstDay, event.start < weekEnd else { return nil }
            let lastMoment = max(event.start, event.end.addingTimeInterval(-1))
            let first = days.lastIndex { $0 <= event.start } ?? 0
            let last = days.lastIndex { $0 <= lastMoment } ?? 0
            return Bar(id: event.id, row: 0, first: first, last: last)
        }
        .sorted { ($0.first, $1.last, $0.id) < ($1.first, $0.last, $1.id) }
        var rowEnds: [Int] = []
        let placed = spans.map { bar -> Bar in
            var bar = bar
            bar.row = rowEnds.firstIndex { $0 < bar.first } ?? rowEnds.count
            if bar.row == rowEnds.count { rowEnds.append(bar.last) } else { rowEnds[bar.row] = bar.last }
            return bar
        }
        guard rowEnds.count > maxRows else { return Layout(bars: placed, more: [:], rowCount: rowEnds.count) }
        var more: [Int: Int] = [:]
        for bar in placed where bar.row >= maxRows - 1 {
            for day in bar.first...bar.last { more[day, default: 0] += 1 }
        }
        return Layout(bars: placed.filter { $0.row < maxRows - 1 }, more: more, rowCount: maxRows)
    }
}
