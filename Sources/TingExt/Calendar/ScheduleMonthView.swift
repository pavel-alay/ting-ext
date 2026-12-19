import BobukUI
import SwiftUI
import CalendarCore

/// Six weeks that scroll a week at a time with the cursor, the day's events as chips (as many as fit, then
/// "+N"), and the cursor day's events beside them. A month's first day reads "1 Jan", or "1 Jan 2027".
/// All-day events over several days are one bar across their days of each week, above the chips.
struct ScheduleMonthView: View {
    let browser: ScheduleBrowser
    let now: Date
    let onAction: (ScheduleKeyAction) -> Void
    let onFocus: (String) -> Void

    var body: some View {
        let calendar = browser.calendar
        let cursor = browser.cursor.date
        let grid = ScheduleDates.monthWindow(from: browser.monthTop, calendar: calendar)
        // Days the loaded window does not cover show no chips until theirs load.
        let loaded = browser.gridTop.map { Set(ScheduleDates.monthWindow(from: $0, calendar: calendar)) } ?? []
        // With H: one-colour chips showing only their start times, for sharing the screen.
        let events = browser.display(browser.gridEvents) { $0.isAllDay ? "All day" : ScheduleFormat.time($0.start) }
        let multiDay = events.filter { ScheduleAllDayBand.isMultiDay($0, calendar: calendar) }
        let multiDayIDs = Set(multiDay.map(\.id))
        let chips = events.filter { !multiDayIDs.contains($0.id) }
        let summaries = grid.map { day in
            guard loaded.contains(day) else { return ScheduleDaySummary(date: day, count: 0, colorHexes: []) }
            return ScheduleSummaries.make(events: chips, days: [day], calendar: calendar)[0]
        }
        VStack(alignment: .leading, spacing: 10) {
            Text(ScheduleFormat.windowTitle(ScheduleDates.monthWindowTitle(grid, calendar: calendar)))
                .scaledFont(size: ScheduleType.title, weight: .bold)
            HStack(alignment: .top, spacing: 14) {
                VStack(spacing: 3) {
                    ScheduleWeekdayHeader(calendar: calendar)
                    ForEach(0..<6, id: \.self) { row in
                        let days = Array(grid[(row * 7)..<(row * 7 + 7)])
                        let bars = ScheduleAllDayBand.layout(days.allSatisfy(loaded.contains) ? multiDay : [], days: days,
                                                             calendar: calendar, maxRows: Self.barRows)
                        let barRows = bars.more.isEmpty ? bars.rowCount : Self.barRows - 1
                        HStack(spacing: 3) {
                            ForEach(Array(summaries[(row * 7)..<(row * 7 + 7)].enumerated()), id: \.element.date) { index, summary in
                                ScheduleMonthCell(summary: summary, label: ScheduleFormat.monthCellDay(summary.date, calendar: calendar),
                                                  shortLabel: ScheduleFormat.monthCellDay(summary.date, calendar: calendar, full: false),
                                                  isFirst: calendar.component(.day, from: summary.date) == 1,
                                                  isToday: calendar.isDate(summary.date, inSameDayAs: now),
                                                  isCursor: summary.date == cursor, gridFocused: !browser.paneFocused,
                                                  barRows: barRows, hiddenBars: bars.more[index] ?? 0)
                                    .onTapGesture { onAction(.move(.day(ScheduleFormat.days(from: cursor, to: summary.date,
                                                                                             calendar: calendar)))) }
                            }
                        }
                        .overlay(alignment: .topLeading) {
                            ScheduleMonthBars(bars: bars.bars, events: multiDay)
                        }
                        .frame(maxHeight: .infinity)
                    }
                }
                if browser.monthPaneShown {
                    ScheduleDayPane(date: cursor, events: browser.display(browser.cursorDayEvents(now: now)) { _ in "Busy" },
                                    focusedID: browser.focusedEventID, detailsShown: browser.detailsShown,
                                    onFocus: onFocus)
                }
            }
        }
    }

    /// Bar rows a week shows before the rest count in "+N".
    private static let barRows = 3
}

/// A week's multi-day bars, laid over its cells below the day numbers.
private struct ScheduleMonthBars: View {
    let bars: [ScheduleAllDayBand.Bar]
    let events: [ScheduleEvent]
    @Environment(\.panelTextScale) private var scale

    var body: some View {
        GeometryReader { geometry in
            let gap: CGFloat = 3
            let cell = (geometry.size.width - gap * 6) / 7
            let chipHeight = ScheduleMonthCell.chipHeight * scale
            let top = 4 + ScheduleMonthCell.numberHeight * scale + 2
            ForEach(bars, id: \.id) { bar in
                if let event = events.first(where: { $0.id == bar.id }) {
                    let span = CGFloat(bar.last - bar.first + 1)
                    ScheduleMonthChip(event: event)
                        .frame(width: span * cell + (span - 1) * gap - 8, height: chipHeight)
                        .offset(x: CGFloat(bar.first) * (cell + gap) + 4, y: top + CGFloat(bar.row) * (chipHeight + 2))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct ScheduleWeekdayHeader: View {
    let calendar: Calendar

    var body: some View {
        HStack(spacing: 3) {
            ForEach(ScheduleFormat.weekdaySymbols(calendar), id: \.self) { symbol in
                Text(symbol.uppercased()).scaledFont(size: 9.5, weight: .semibold).tracking(1)
                    .foregroundStyle(Color.tingMuted)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    .padding(.leading, 6)
            }
        }
        .accessibilityHidden(true)
    }
}

/// Year's day number and cursor ring, then the day's events as chips.
private struct ScheduleMonthCell: View {
    let summary: ScheduleDaySummary
    let label: String
    /// `label` without the year.
    let shortLabel: String
    /// A month's first day: bold, as the window scrolls across months.
    let isFirst: Bool
    let isToday: Bool
    let isCursor: Bool
    /// False while Tab gave the keys to the day pane: the cursor ring dims.
    let gridFocused: Bool
    /// Rows the week's multi-day bars take above the chips.
    let barRows: Int
    /// Multi-day events of this day left out of the bars: counted in "+N".
    let hiddenBars: Int
    @Environment(\.panelTextScale) private var scale

    static let numberHeight: CGFloat = 18
    static let chipHeight: CGFloat = 15

    var body: some View {
        let numberHeight = Self.numberHeight * scale
        let chipHeight = Self.chipHeight * scale
        VStack(alignment: .leading, spacing: 2) {
            // A narrow cell (the day pane open) drops the year, then shrinks "1 Jan" rather than cut it.
            ViewThatFits(in: .horizontal) {
                Text(label)
                Text(shortLabel)
                Text(shortLabel).minimumScaleFactor(0.6)
            }
                .lineLimit(1)
                .font(.system(size: 13 * scale, weight: isFirst ? .bold : .regular).monospacedDigit())
                .foregroundStyle(ScheduleDayMark.ink(isToday: isToday, isCursor: isCursor, muted: false))
                .frame(minWidth: 22 * scale, minHeight: numberHeight)
                .padding(.horizontal, 2)
                .modifier(ScheduleDayMark(isToday: isToday, isCursor: isCursor, gridFocused: gridFocused))
            GeometryReader { geometry in
                let reserved = CGFloat(barRows) * (chipHeight + 2)
                let fit = max(0, Int((geometry.size.height - reserved + 2) / (chipHeight + 2)))
                let events = summary.events
                let shown = events.count + hiddenBars > fit ? max(fit - 1, 0) : events.count
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(events.prefix(shown)) { event in
                        ScheduleMonthChip(event: event).frame(height: chipHeight)
                    }
                    if events.count + hiddenBars > shown, fit > 0 {
                        Text("+\(events.count + hiddenBars - shown)").scaledFont(size: 10).foregroundStyle(Color.tingMuted)
                            .frame(height: chipHeight).padding(.leading, 4)
                    }
                }
                .padding(.top, reserved)
            }
        }
        .padding(4)
        .frame(minWidth: 0, maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.tingInk.opacity(0.035)))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(ScheduleFormat.shortDay(summary.date)), \(summary.count) event\(summary.count == 1 ? "" : "s")")
        .accessibilityAddTraits(isCursor ? .isSelected : [])
    }
}

/// One event in a Month cell: its calendar color and title, filled like Week's all-day bars.
private struct ScheduleMonthChip: View {
    let event: ScheduleEvent

    var body: some View {
        Text(event.title).scaledFont(size: 10).lineLimit(1)
            .foregroundStyle(event.isBusy ? Color.tingInk : Color.tingMuted)
            .padding(.leading, 5).padding(.trailing, 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 3)
                .fill(event.isAllDay ? ScheduleFormat.color(event.calendarColorHex).opacity(0.25) : Color.tingInk.opacity(0.05)))
            .overlay(alignment: .leading) {
                Rectangle().fill(ScheduleFormat.color(event.calendarColorHex)).frame(width: 2)
            }
            .clipShape(RoundedRectangle(cornerRadius: 3))
    }
}
