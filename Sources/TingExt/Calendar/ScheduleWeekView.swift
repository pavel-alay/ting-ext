import BobukUI
import SwiftUI
import CalendarCore

/// Seven columns on an hour grid: 9–18, widened to the week's events; all-day events in a band above it.
struct ScheduleWeekView: View {
    let browser: ScheduleBrowser
    let now: Date
    let onAction: (ScheduleKeyAction) -> Void
    let onFocus: (String) -> Void
    @Environment(\.panelTextScale) private var scale

    var body: some View {
        let calendar = browser.calendar
        let cursor = browser.cursor.date
        let days = ScheduleDates.week(containing: cursor, calendar: calendar)
        let loaded = days.first.map { browser.detailRange?.contains($0) == true } ?? false
        // With H: one-colour blocks showing only their times, for sharing the screen.
        let shown = loaded ? browser.display(browser.detailEvents.filter { !$0.isDeclined }) {
            $0.isAllDay ? "All day" : ScheduleFormat.range($0.start, $0.end)
        } : []
        let events = shown.filter { !$0.isAllDay }
        let allDay = shown.filter(\.isAllDay)
        let hours = ScheduleDates.weekHours(events: events, days: days, calendar: calendar)
        let focused = browser.detailsShown ? browser.focusedEvent(now: now) : nil
        VStack(alignment: .leading, spacing: 8) {
            Text(ScheduleFormat.weekTitle(days, calendar: calendar)).scaledFont(size: ScheduleType.title, weight: .bold)
            VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 3) {
                Color.clear.frame(width: 26 * scale, height: 1)
                ForEach(days, id: \.self) { day in
                    let isCursor = day == cursor
                    let isToday = calendar.isDate(day, inSameDayAs: now)
                    // The day number marked as in Month and Year: solid accent for the cursor, a tint for today.
                    HStack(spacing: 3) {
                        Text(ScheduleFormat.weekdayShort(day)).scaledFont(size: ScheduleType.weekday)
                            .foregroundStyle(isToday ? Color.tingAmber : (isCursor ? Color.tingInk : Color.tingMuted))
                        Text("\(calendar.component(.day, from: day))").scaledFont(size: ScheduleType.dayHeader, weight: .bold)
                            .foregroundStyle(ScheduleDayMark.ink(isToday: isToday, isCursor: isCursor, muted: false))
                            .padding(.horizontal, 3)
                            .modifier(ScheduleDayMark(isToday: isToday, isCursor: isCursor, gridFocused: true))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture { onAction(.move(.day(ScheduleFormat.days(from: cursor, to: day, calendar: calendar)))) }
                }
            }
            ScheduleAllDayStrip(days: days, cursor: cursor, events: allDay, calendar: calendar,
                                focusedID: browser.focusedEventID, expanded: browser.allDayExpanded,
                                onAction: onAction, onFocus: onFocus)
            HStack(spacing: 3) {
                VStack(spacing: 0) {
                    ForEach(Array(hours), id: \.self) { hour in
                        Text("\(hour)").scaledFont(size: ScheduleType.time, design: .monospaced).foregroundStyle(Color.tingMuted)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                    }
                }
                .frame(width: 26 * scale)
                ForEach(days, id: \.self) { day in
                    ScheduleWeekColumn(day: day, hours: hours, calendar: calendar,
                                       events: events, now: now,
                                       focusedID: day == cursor ? browser.focusedEventID : nil,
                                       onFocus: { id in
                                           if day != cursor {
                                               onAction(.move(.day(ScheduleFormat.days(from: cursor, to: day, calendar: calendar))))
                                           }
                                           onFocus(id)
                                       })
                }
            }
            .frame(maxHeight: .infinity)
            .overlay(alignment: .bottomTrailing) {
                if let focused {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(focused.title).scaledFont(size: 12, weight: .semibold).lineLimit(2)
                        ScheduleEventDetails(event: focused)
                    }
                    .padding(10)
                    .frame(width: 230 * scale, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 9).fill(Color.tingPanel)
                        .shadow(color: .black.opacity(0.35), radius: 10, y: 4))
                    .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.tingAmber.opacity(0.5)))
                    .padding(8)
                }
            }
            }
        }
    }
}

/// The week's all-day events as bars across their days: two rows and "+N", or all of them after A or a click
/// on "+N"; nothing in a week without any.
private struct ScheduleAllDayStrip: View {
    let days: [Date]
    let cursor: Date
    let events: [ScheduleEvent]
    let calendar: Calendar
    let focusedID: String?
    let expanded: Bool
    let onAction: (ScheduleKeyAction) -> Void
    let onFocus: (String) -> Void
    @Environment(\.panelTextScale) private var scale

    var body: some View {
        let layout = ScheduleAllDayBand.layout(events, days: days, calendar: calendar, maxRows: expanded ? .max : 3)
        let rowHeight = 19 * scale
        if layout.rowCount > 0 {
            // Columns line up with the hour grid's: the hour labels' width, then 3-point gaps.
            GeometryReader { geometry in
                let label = 26 * scale
                let column = (geometry.size.width - label - 3 * CGFloat(days.count)) / CGFloat(days.count)
                let x = { (day: Int) in label + 3 + CGFloat(day) * (column + 3) }
                ZStack(alignment: .topLeading) {
                    ForEach(layout.bars, id: \.id) { bar in
                        if let event = events.first(where: { $0.id == bar.id }) {
                            let span = CGFloat(bar.last - bar.first + 1)
                            ScheduleAllDayBar(event: event, focused: event.id == focusedID)
                                .frame(width: span * column + (span - 1) * 3, height: rowHeight - 2)
                                .offset(x: x(bar.first), y: CGFloat(bar.row) * rowHeight)
                                .onTapGesture { focus(event.id, first: bar.first, last: bar.last) }
                        }
                    }
                    ForEach(layout.more.sorted { $0.key < $1.key }, id: \.key) { day, count in
                        Text("+\(count)").scaledFont(size: ScheduleType.allDay).foregroundStyle(Color.tingMuted)
                            .frame(width: column, height: rowHeight - 2, alignment: .leading)
                            .padding(.leading, 4)
                            .contentShape(Rectangle())
                            .offset(x: x(day), y: CGFloat(layout.rowCount - 1) * rowHeight)
                            .onTapGesture { onAction(.toggleAllDay) }
                            .accessibilityLabel("\(count) more all-day events")
                            .accessibilityAddTraits(.isButton)
                    }
                }
            }
            .frame(height: CGFloat(layout.rowCount) * rowHeight)
        }
    }

    /// A click focuses the event; off the cursor day it first moves the cursor to the event's first day.
    private func focus(_ id: String, first: Int, last: Int) {
        let cursorIndex = days.firstIndex(of: cursor)
        if cursorIndex.map({ !(first...last).contains($0) }) ?? true { moveCursor(to: first) }
        onFocus(id)
    }

    private func moveCursor(to day: Int) {
        onAction(.move(.day(ScheduleFormat.days(from: cursor, to: days[day], calendar: calendar))))
    }
}

private struct ScheduleAllDayBar: View {
    let event: ScheduleEvent
    let focused: Bool

    var body: some View {
        Text(event.title).scaledFont(size: ScheduleType.allDay).lineLimit(1)
            .foregroundStyle(event.isBusy ? Color.tingInk : Color.tingMuted)
            .padding(.leading, 6)
            .padding(.trailing, 4)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 3)
                .fill(focused ? Color.tingAmber.opacity(0.5)
                      : (event.isBusy ? Color.tingAmber.opacity(0.22) : Color.tingInk.opacity(0.06))))
            .overlay(alignment: .leading) {
                Rectangle().fill(ScheduleFormat.color(event.calendarColorHex)).frame(width: 3)
            }
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .contentShape(Rectangle())
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(event.title), all day")
            .accessibilityAddTraits(focused ? .isSelected : [])
    }
}

private struct ScheduleWeekColumn: View {
    let day: Date
    let hours: Range<Int>
    let calendar: Calendar
    let events: [ScheduleEvent]
    let now: Date
    let focusedID: String?
    let onFocus: (String) -> Void

    var body: some View {
        GeometryReader { geometry in
            let height = geometry.size.height
            let shown = events.filter { span(of: $0) != nil }
            let lanes = ScheduleLanes.assign(shown)
            ZStack(alignment: .topLeading) {
                ForEach(1..<max(hours.count, 1), id: \.self) { index in
                    Rectangle().fill(Color.tingMuted.opacity(0.18)).frame(height: 0.5)
                        .offset(y: CGFloat(index) / CGFloat(hours.count) * height)
                }
                ForEach(shown) { event in
                    if let travel = travelSpan(of: event) {
                        let placement = lanes[event.id] ?? .init(lane: 0, laneCount: 1)
                        let laneWidth = (geometry.size.width - 4) / CGFloat(placement.laneCount)
                        ScheduleWeekTravel(event: event, height: (travel.upperBound - travel.lowerBound) * height,
                                           fill: fill(event))
                            .frame(width: max(laneWidth - 1, 4), height: (travel.upperBound - travel.lowerBound) * height)
                            .offset(x: 2 + CGFloat(placement.lane) * laneWidth, y: travel.lowerBound * height)
                    }
                    if let span = span(of: event) {
                        let placement = lanes[event.id] ?? .init(lane: 0, laneCount: 1)
                        let laneWidth = (geometry.size.width - 4) / CGFloat(placement.laneCount)
                        let focused = event.id == focusedID
                        // With travel above, the two read as one block: square corners where they meet.
                        let joined = travelSpan(of: event) != nil
                        let shape = UnevenRoundedRectangle(topLeadingRadius: joined ? 0 : 3, bottomLeadingRadius: 3,
                                                           bottomTrailingRadius: 3, topTrailingRadius: joined ? 0 : 3)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(event.title).scaledFont(size: ScheduleType.weekEventTitle).lineLimit(2)
                        }
                        .padding(.horizontal, 4)
                        .padding(.vertical, 2)
                        .frame(width: max(laneWidth - 1, 4), height: max(12, (span.upperBound - span.lowerBound) * height),
                               alignment: .topLeading)
                        .background(shape.fill(fill(event)))
                        .overlay(alignment: .leading) {
                            Rectangle().fill(ScheduleFormat.color(event.calendarColorHex)).frame(width: 3)
                        }
                        .clipShape(shape)
                        .offset(x: 2 + CGFloat(placement.lane) * laneWidth, y: span.lowerBound * height)
                        .onTapGesture { onFocus(event.id) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(event.title), \(ScheduleFormat.range(event.start, event.end))")
                        .accessibilityAddTraits(focused ? .isSelected : [])
                    }
                }
                if let nowY = fraction(of: now) {
                    Rectangle().fill(Color.tingAmber).frame(height: 1.5)
                        .overlay(alignment: .leading) { Circle().fill(Color.tingAmber).frame(width: 6, height: 6).offset(x: -3) }
                        .offset(y: nowY * height - 0.75)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
        }
        .background(RoundedRectangle(cornerRadius: 5).fill(Color.tingSuccess.opacity(0.07)))
        .frame(maxWidth: .infinity)
    }

    /// Where `date` falls in the column, from 0 at the top to 1 at the bottom; nil off this day's shown hours.
    private func fraction(of date: Date) -> CGFloat? {
        guard calendar.isDate(date, inSameDayAs: day),
              let first = calendar.date(byAdding: .hour, value: hours.lowerBound, to: day),
              let last = calendar.date(byAdding: .hour, value: hours.upperBound, to: day),
              date >= first, date <= last else { return nil }
        return CGFloat(date.timeIntervalSince(first) / last.timeIntervalSince(first))
    }

    /// The event's top and bottom as fractions of the column, clipped to this day and the shown hours.
    private func span(of event: ScheduleEvent) -> ClosedRange<CGFloat>? {
        span(from: event.start, to: event.end)
    }

    private func fill(_ event: ScheduleEvent) -> Color {
        Color.tingAmber.opacity(event.id == focusedID ? 0.5 : (event.isBusy ? 0.22 : 0.1))
    }

    /// The travel time before the event, on the day it starts.
    private func travelSpan(of event: ScheduleEvent) -> ClosedRange<CGFloat>? {
        guard event.travelTime > 0, calendar.isDate(event.start, inSameDayAs: day) else { return nil }
        return span(from: event.busyStart, to: event.start)
    }

    private func span(from startDate: Date, to endDate: Date) -> ClosedRange<CGFloat>? {
        guard let first = calendar.date(byAdding: .hour, value: hours.lowerBound, to: day),
              let last = calendar.date(byAdding: .hour, value: hours.upperBound, to: day) else { return nil }
        let start = max(startDate, first)
        let end = min(endDate, last)
        guard end > start else { return nil }
        let total = last.timeIntervalSince(first)
        return CGFloat(start.timeIntervalSince(first) / total)...CGFloat(end.timeIntervalSince(first) / total)
    }
}

/// Travel time above its event in Week: half the event's fill, its left line hatched in the calendar color
/// (running into the event's solid line), and the car with the duration where the block is tall enough.
private struct ScheduleWeekTravel: View {
    let event: ScheduleEvent
    let height: CGFloat
    /// The event's own fill; travel takes half of it.
    let fill: Color
    @Environment(\.panelTextScale) private var scale

    var body: some View {
        let shape = UnevenRoundedRectangle(topLeadingRadius: 3, bottomLeadingRadius: 0,
                                           bottomTrailingRadius: 0, topTrailingRadius: 3)
        shape.fill(fill.opacity(0.5))
            .overlay(alignment: .leading) {
                ScheduleTravelBar(color: ScheduleFormat.color(event.calendarColorHex)).frame(width: 3)
            }
            .overlay(alignment: .topLeading) {
                if height >= 13 * scale {
                    HStack(spacing: 3) {
                        Image(systemName: "car.fill").scaledFont(size: 9)
                        Text(ScheduleFormat.duration(from: event.busyStart, to: event.start)).scaledFont(size: 10)
                    }
                    .foregroundStyle(Color.tingMuted)
                    .padding(.leading, 7).padding(.top, 1)
                }
            }
            .clipShape(shape)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Travel to \(event.title), \(ScheduleFormat.duration(from: event.busyStart, to: event.start))")
    }
}
