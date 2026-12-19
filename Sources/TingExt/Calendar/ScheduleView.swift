import BobukCore
import BobukUI
import SwiftUI
import CalendarCore

struct ScheduleView: View {
    let model: ScheduleModel
    let onRefresh: () -> Void
    let onRequestAccess: () -> Void
    let onOpenPrivacy: () -> Void
    let onSelect: (String) -> Void
    let onJoin: (String) -> Void
    let onOpenSettings: () -> Void
    var onAction: (ScheduleKeyAction) -> Void = { _ in }
    var onFocusEvent: (String) -> Void = { _ in }
    var onClose: () -> Void = {}
    var onZoom: (Int) -> Void = { _ in }
    var gear = GearMenu()

    var body: some View {
        ScheduleCard(model: model, onRefresh: onRefresh, onRequestAccess: onRequestAccess,
                     onOpenPrivacy: onOpenPrivacy, onSelect: onSelect, onJoin: onJoin,
                     onOpenSettings: onOpenSettings, onAction: onAction, onFocusEvent: onFocusEvent,
                     onClose: onClose, onZoom: onZoom, gear: gear)
            .tingPanelTextScale()
    }
}

private struct ScheduleCard: View {
    @Bindable var model: ScheduleModel
    let onRefresh: () -> Void
    let onRequestAccess: () -> Void
    let onOpenPrivacy: () -> Void
    let onSelect: (String) -> Void
    let onJoin: (String) -> Void
    let onOpenSettings: () -> Void
    let onAction: (ScheduleKeyAction) -> Void
    let onFocusEvent: (String) -> Void
    let onClose: () -> Void
    let onZoom: (Int) -> Void
    let gear: GearMenu
    @Environment(\.panelTextScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                if model.showHeader {
                    Image(systemName: "calendar").font(.system(size: 13 * scale, weight: .semibold))
                        .foregroundStyle(Color.tingAmber).accessibilityHidden(true)
                    MonoLabel("Ting Ext  ·  Calendar", size: 10, tracking: 2).foregroundStyle(Color.tingAmber)
                }
                Spacer(minLength: 0)
                ScheduleTabs(mode: model.mode) { onAction(.switchMode($0)) }
                if model.isLoading { ProgressView().controlSize(.small) }
                // With the header off only the tabs show, as before nothing did: no refresh button to take focus.
                if model.showHeader {
                    GlyphButton(.reload, label: "Refresh", help: "Refresh · ⌘R", palette: TingPickerStyle.palette,
                                width: 22, height: 22, glyphSize: 13, action: onRefresh)
                        .focusable(false)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityAddTraits(.isHeader)
            .padding(.bottom, 14)
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            Rectangle().fill(Color.tingAmber.opacity(0.3)).frame(height: 1).padding(.top, 12)
            HintFooter(hints: commands.hints, palette: TingPickerStyle.palette, onSettings: onOpenSettings,
                       menuSections: commands.menuSections, gear: gear)
                .padding(.top, 10)
        }
        .foregroundStyle(Color.tingInk)
        .padding(.horizontal, 20)
        .padding(.top, model.showHeader ? 20 : 18)
        .padding(.bottom, 16)
        // The panel sets the width on open and while it is dragged; offscreen renders use the standard one.
        .frame(width: model.maxCardWidth.isFinite ? model.maxCardWidth : SchedulePanel.width * scale)
        .background(PanelDragArea(key: "calendar"))
        .pickerPanel(palette: TingPickerStyle.palette)
        .background {
            RoundedRectangle(cornerRadius: PickerMetrics.panelRadius, style: .continuous)
                .fill(Color.tingPanel)
                .windowShadowFollowsSize()
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Calendar")
    }

    private var commands: ScheduleCommands {
        ScheduleCommands(model: model, onAction: onAction, onRefresh: onRefresh, onClose: onClose, onZoom: onZoom)
    }

    @ViewBuilder private var content: some View {
        if let error = model.error {
            ScheduleMessage(symbol: "exclamationmark.triangle", title: "Calendar could not be loaded", detail: error,
                            button: "Try Again", action: onRefresh)
        } else {
            switch model.access {
            case .notDetermined:
                ScheduleMessage(symbol: "calendar.badge.plus", title: "See your schedule in Ting",
                                detail: "Allow read access to macOS Calendar. Ting does not change events or store their contents.",
                                button: "Allow Calendar Access", action: onRequestAccess)
            case .denied, .restricted, .writeOnly:
                ScheduleMessage(symbol: "calendar.badge.exclamationmark", title: "Calendar access is off",
                                detail: "Give Ting full Calendar access in System Settings to show events and availability.",
                                button: "Open Calendar Privacy", action: onOpenPrivacy)
            case .fullAccess:
                switch model.mode {
                case .day:
                    ScheduleContent(plan: model.dayPlan, now: model.now, cursorDay: model.browser.cursor.date,
                                    showsAvailability: model.browser.isToday(model.now),
                                    hasCalendars: !model.calendars.isEmpty,
                                    hasSelection: model.selectedCalendarIDs?.isEmpty != true,
                                    selectedRowID: model.selectedRowID, message: model.message,
                                    onSelect: onSelect, onJoin: onJoin)
                case .week:
                    ScheduleWeekView(browser: model.browser, now: model.now, onAction: onAction, onFocus: onFocusEvent)
                case .month:
                    ScheduleMonthView(browser: model.browser, now: model.now, onAction: onAction, onFocus: onFocusEvent)
                case .year:
                    ScheduleYearView(browser: model.browser, now: model.now, onAction: onAction, onFocus: onFocusEvent)
                }
            }
        }
    }
}

private struct ScheduleMessage: View {
    let symbol: String
    let title: String
    let detail: String
    let button: String
    let action: () -> Void
    @Environment(\.panelTextScale) private var scale

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: symbol).scaledFont(size: 28, weight: .light).foregroundStyle(Color.tingAmber)
                .accessibilityHidden(true)
            Text(title).scaledFont(size: 16, weight: .semibold)
            Text(detail).scaledFont(size: 12).foregroundStyle(Color.tingMuted).multilineTextAlignment(.center)
                .frame(maxWidth: 380 * scale)
            Button(button, action: action).buttonStyle(.tingQuiet(prominent: true))
        }
        .frame(maxWidth: .infinity, minHeight: 300)
        .accessibilityElement(children: .contain)
    }
}

private struct ScheduleContent: View {
    let plan: SchedulePlan
    let now: Date
    /// The list opens scrolled to this day, with the days before it above, out of view.
    let cursorDay: Date
    let showsAvailability: Bool
    let hasCalendars: Bool
    let hasSelection: Bool
    let selectedRowID: String?
    let message: String?
    let onSelect: (String) -> Void
    let onJoin: (String) -> Void

    private var shownDays: [ScheduleDay] {
        let shown = plan.days.filter { !$0.events.isEmpty || !$0.freeSlots.isEmpty || $0.date == cursorDay }
        return shown.isEmpty ? Array(plan.days.prefix(1)) : shown
    }

    /// The cursor day's header, or the first shown day after it.
    private var anchorID: String? {
        (shownDays.first { $0.date >= cursorDay } ?? shownDays.last).map(ScheduleDayView.headID)
    }

    @State private var rowFrames = RowFrames()

    /// A row already in full view never moves the list. A day's first event that needs scrolling in
    /// brings its day header along, so stepping up into a day shows the day it belongs to.
    private func scrollTarget(for rowID: String) -> String {
        for day in shownDays {
            guard let first = day.events.first, day.rowID(for: first) == rowID else { continue }
            if rowFrames.isFullyVisible(rowID) { return rowID }
            return ScheduleDayView.headID(day)
        }
        return rowID
    }

    private var firstRowIDs: Set<String> {
        Set(shownDays.compactMap { day in day.events.first.map(day.rowID(for:)) })
    }

    private func scrollToCursorDay(_ proxy: ScrollViewProxy) {
        guard let anchorID else { return }
        DispatchQueue.main.async { proxy.scrollTo(anchorID, anchor: .top) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if showsAvailability { AvailabilityCard(availability: plan.availability, now: now) }
            if let message {
                Label(message, systemImage: "exclamationmark.circle")
                    .scaledFont(size: 11.5).foregroundStyle(Color.tingAmber)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.updatesFrequently)
            }
            if !hasCalendars {
                Text("No calendars are available in macOS Calendar.")
                    .scaledFont(size: 12).foregroundStyle(Color.tingMuted)
                    .frame(maxWidth: .infinity, minHeight: 160, alignment: .center)
            } else if !hasSelection {
                Text("No calendars are selected. Choose calendars in Settings › Calendar.")
                    .scaledFont(size: 12).foregroundStyle(Color.tingMuted)
                    .frame(maxWidth: .infinity, minHeight: 160, alignment: .center)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        // Not lazy: scrollTo must reach rows inside days that have not been laid out yet.
                        VStack(alignment: .leading, spacing: 16) {
                            ForEach(shownDays) { day in
                                ScheduleDayView(day: day, now: now, selectedRowID: selectedRowID,
                                                onSelect: onSelect, onJoin: onJoin,
                                                onFirstRowFrame: { rowFrames.frames[$0] = $1 })
                            }
                        }
                        .padding(.vertical, 2)
                        // Days keep their place; the scroller sits in the gutter at the card's edge.
                        .padding(.horizontal, 20)
                    }
                    .scrollIndicators(.automatic)
                    .coordinateSpace(name: ScheduleDayView.scrollSpace)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { rowFrames.viewportHeight = $0 }
                    // Refreshes and day rollover replace the first events: drop frames of rows that are gone.
                    .onChange(of: firstRowIDs) { rowFrames.keep(firstRowIDs) }
                    .padding(.horizontal, -20)
                    // Minimal scroll, as in native lists: rows already in view stay where they are.
                    .onChange(of: selectedRowID) {
                        if let selectedRowID { proxy.scrollTo(scrollTarget(for: selectedRowID)) }
                    }
                    // A new cursor day, or days loaded above it: the cursor day back at the top. After the
                    // selection's own scroll, and a turn later, so the new rows are laid out.
                    .onAppear { scrollToCursorDay(proxy) }
                    .onChange(of: [cursorDay, shownDays.first?.date]) { scrollToCursorDay(proxy) }
                }
                .frame(minHeight: 260, maxHeight: .infinity)
                .accessibilityLabel("Upcoming calendar events")
            }
        }
    }
}

/// Where each day's first event sits in the scroll view. A plain class, so a scroll does not redraw the list.
@MainActor
private final class RowFrames {
    var frames: [String: CGRect] = [:]
    var viewportHeight: CGFloat = 0

    func isFullyVisible(_ rowID: String) -> Bool {
        guard let frame = frames[rowID] else { return false }
        return frame.minY >= -0.5 && frame.maxY <= viewportHeight + 0.5
    }

    func keep(_ rowIDs: Set<String>) {
        frames = frames.filter { rowIDs.contains($0.key) }
    }
}

private struct AvailabilityCard: View {
    let availability: ScheduleAvailability
    let now: Date
    @Environment(\.panelTextScale) private var scale

    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(isBusy ? Color.tingAmber : Color.green.opacity(0.8)).frame(width: 9 * scale, height: 9 * scale)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).scaledFont(size: 15, weight: .semibold)
                Text(detail).scaledFont(size: 11).foregroundStyle(Color.tingMuted)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 9).fill(Color.tingInk.opacity(0.055)))
        .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(Color.tingStroke.opacity(0.55), lineWidth: 0.75))
        .accessibilityElement(children: .combine)
    }

    private var isBusy: Bool {
        if case .busy = availability { return true }
        return false
    }

    private var title: String {
        switch availability {
        case .busy(let event): "Busy · \(event.title)"
        case .free: "Available"
        }
    }

    private var detail: String {
        switch availability {
        case .busy(let event):
            return event.isAllDay ? "Busy all day" : "Until \(ScheduleFormat.time(event.end))"
        case .free(let until):
            guard let until else { return "Free for the rest of today" }
            return "Free for \(ScheduleFormat.duration(from: now, to: until)) · until \(ScheduleFormat.time(until))"
        }
    }
}

private struct ScheduleDayView: View {
    let day: ScheduleDay
    let now: Date
    let selectedRowID: String?
    let onSelect: (String) -> Void
    let onJoin: (String) -> Void
    let onFirstRowFrame: (String, CGRect) -> Void

    static let scrollSpace = "schedule-scroll"

    /// Scroll target for the header plus the rows up to the first event.
    static func headID(_ day: ScheduleDay) -> String {
        "day-head@\(Int(day.date.timeIntervalSinceReferenceDate))"
    }

    var body: some View {
        let rows = day.rows
        let headCount = (rows.firstIndex { if case .event = $0 { true } else { false } } ?? rows.count - 1) + 1
        VStack(alignment: .leading, spacing: 6) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 8) {
                    Text(ScheduleFormat.day(day.date, now: now)).scaledFont(size: ScheduleType.dayHeader, weight: .bold)
                    Rectangle().fill(Color.tingStroke.opacity(0.45)).frame(height: 0.75)
                }
                if rows.isEmpty {
                    Text("No events").scaledFont(size: 11).foregroundStyle(Color.tingMuted).padding(.leading, 94)
                }
                // The head ends with the day's first event, the only row whose frame is needed.
                ForEach(rows.prefix(headCount)) { rowView($0, measured: true) }
            }
            .id(Self.headID(day))
            ForEach(rows.dropFirst(headCount)) { rowView($0, measured: false) }
        }
    }

    @ViewBuilder
    private func rowView(_ row: ScheduleDay.Row, measured: Bool) -> some View {
        switch row {
        case .event(let event):
            let rowID = day.rowID(for: event)
            // Travel on the day the event starts; a copy on a later day has none.
            if event.travelTime > 0, Calendar.autoupdatingCurrent.isDate(event.start, inSameDayAs: day.date) {
                ScheduleTravelRow(event: event)
            }
            let eventRow = ScheduleEventRow(event: event, now: now, selected: rowID == selectedRowID,
                                            onSelect: { onSelect(rowID) }, onJoin: { onJoin(rowID) })
                .id(rowID)
            if measured {
                eventRow.onGeometryChange(for: CGRect.self) { $0.frame(in: .named(Self.scrollSpace)) } action: {
                    onFirstRowFrame(rowID, $0)
                }
            } else {
                eventRow
            }
        case .free(let slot): ScheduleFreeRow(slot: slot)
        }
    }
}

private struct ScheduleEventRow: View {
    let event: ScheduleEvent
    let now: Date
    let selected: Bool
    let onSelect: () -> Void
    let onJoin: () -> Void
    @Environment(\.panelTextScale) private var scale

    var body: some View {
        Button(action: onSelect) {
            PickerRow(selected: selected, palette: TingPickerStyle.palette) {
                HStack(alignment: .top, spacing: 10) {
                    Text(event.isAllDay ? "all day" : ScheduleFormat.range(event.start, event.end))
                        .scaledFont(size: 10.5, design: .monospaced).foregroundStyle(Color.tingMuted)
                        .frame(width: 84 * scale, alignment: .trailing)
                    RoundedRectangle(cornerRadius: 2).fill(ScheduleFormat.color(event.calendarColorHex))
                        .frame(width: 4, height: 30 * scale).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(spacing: 6) {
                            Text(event.title).scaledFont(size: 12.5, weight: isCurrent ? .semibold : .medium).lineLimit(2)
                            if let response = event.rsvp {
                                ScheduleRSVPBadge(response: response).scaledFont(size: 10, weight: .medium)
                            }
                            if !event.isBusy {
                                Text("free").scaledFont(size: 9, weight: .semibold).foregroundStyle(Color.tingMuted)
                                    .padding(.horizontal, 5).padding(.vertical, 1)
                                    .background(Capsule().fill(Color.tingInk.opacity(0.06)))
                            }
                        }
                        Text([event.calendarTitle, event.location].compactMap { $0 }.joined(separator: " · "))
                            .scaledFont(size: 10.5).foregroundStyle(Color.tingMuted).lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    if let meeting = event.meeting {
                        HStack(spacing: 4) {
                            Image(systemName: "video.fill").accessibilityHidden(true)
                            Text(meeting.platform.title)
                        }
                        .scaledFont(size: 9.5, weight: .semibold)
                        .foregroundStyle(Color.tingAmber)
                        .lineLimit(1)
                    }
                    if selected {
                        Image(systemName: event.meeting == nil ? "checkmark" : "arrow.up.right")
                            .scaledFont(size: 10, weight: .semibold).foregroundStyle(Color.tingAmber)
                            .accessibilityHidden(true)
                    }
                }
                // A two-line title outgrows the row's minimum height; keep a margin inside the selection plate.
                .padding(.vertical, 4)
            }
        }
        .buttonStyle(.plain)
        // Arrows move the selection; with macOS keyboard navigation on, a focused row would draw a ring
        // that looks like a second selection.
        .focusable(false)
        .simultaneousGesture(TapGesture(count: 2).onEnded(onJoin))
        .help(event.meeting.map { "Join \($0.platform.title)" } ?? "No meeting link")
        .accessibilityLabel(accessibilityLabel)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityHint(event.meeting == nil ? "Selects the event. Return reports that no meeting link was found."
                           : "Return or double-click joins the meeting.")
    }

    private var isCurrent: Bool { event.start <= now && event.end > now }

    private var accessibilityLabel: String {
        let time = event.isAllDay ? "All day" : ScheduleFormat.range(event.start, event.end)
        return [time, event.title, event.calendarTitle, event.rsvp?.title, event.location, event.meeting?.platform.title]
            .compactMap { $0 }.joined(separator: ", ")
    }
}

/// Calendar.app's travel time before an event, as a row of its own: the event's time stays its own.
/// A faded, hatched copy of the event's bar runs down to the event, so the travel reads as part of it.
private struct ScheduleTravelRow: View {
    let event: ScheduleEvent
    @Environment(\.panelTextScale) private var scale

    var body: some View {
        let color = ScheduleFormat.color(event.calendarColorHex)
        HStack(spacing: 10) {
            Text(ScheduleFormat.range(event.busyStart, event.start))
                .scaledFont(size: ScheduleType.time, design: .monospaced).foregroundStyle(Color.tingMuted.opacity(0.8))
                .frame(width: 84 * scale, alignment: .trailing)
            Color.clear.frame(width: 4)
            ScheduleTravelLabel(event: event, size: 11.5)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        // The bar reaches past the row, through the stack spacing, to the top of the event's bar.
        .background(alignment: .leading) {
            ScheduleTravelBar(color: color)
                .frame(width: 4)
                .padding(.leading, 84 * scale + 10)
                .padding(.bottom, -(6 + 5 * scale))
                .accessibilityHidden(true)
        }
        // Event rows get this inset from PickerRow; without it the columns sit left of theirs.
        .padding(.horizontal, PickerMetrics.rowInset)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Travel to \(event.title), \(ScheduleFormat.duration(from: event.busyStart, to: event.start))")
    }
}

/// "Travel time · 25m" with a car, in the event's color: the Day row and every view's details.
struct ScheduleTravelLabel: View {
    let event: ScheduleEvent
    let size: CGFloat

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "car.fill").scaledFont(size: size - 1.5).accessibilityHidden(true)
            Text("Travel time · \(ScheduleFormat.duration(from: event.busyStart, to: event.start))").scaledFont(size: size)
        }
        .foregroundStyle(ScheduleFormat.color(event.calendarColorHex).opacity(0.8))
    }
}

/// The event's color, faded with diagonal hatching: busy time that is not the event itself.
struct ScheduleTravelBar: View {
    let color: Color

    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            context.clip(to: Path(roundedRect: rect, cornerRadius: 2))
            context.fill(Path(rect), with: .color(color.opacity(0.22)))
            var stripes = Path()
            var y = -size.width
            while y < size.height + size.width {
                stripes.move(to: CGPoint(x: 0, y: y + size.width))
                stripes.addLine(to: CGPoint(x: size.width, y: y))
                y += 5
            }
            context.stroke(stripes, with: .color(color.opacity(0.7)), lineWidth: 1.5)
        }
    }
}

private struct ScheduleFreeRow: View {
    let slot: ScheduleFreeSlot
    @Environment(\.panelTextScale) private var scale

    var body: some View {
        HStack(spacing: 10) {
            Text(ScheduleFormat.range(slot.start, slot.end))
                .scaledFont(size: 10.5, design: .monospaced).foregroundStyle(Color.tingMuted)
                .frame(width: 84 * scale, alignment: .trailing)
            Image(systemName: "circle.dotted").scaledFont(size: 11).foregroundStyle(Color.green.opacity(0.8))
                .frame(width: 4).accessibilityHidden(true)
            Text("Free · \(ScheduleFormat.duration(from: slot.start, to: slot.end))")
                .scaledFont(size: 11.5).foregroundStyle(Color.tingMuted)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 3)
        .accessibilityElement(children: .combine)
    }
}

@MainActor
enum ScheduleFormat {
    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()
    private static let weekdayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMM d"
        return formatter
    }()

    private static func formatter(_ template: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.setLocalizedDateFormatFromTemplate(template)
        return formatter
    }
    private static let shortDayFormatter = formatter("EEEMMMd")
    private static let monthTitleFormatter = formatter("MMMMyyyy")
    private static let monthNameFormatter = formatter("LLLL")
    private static let monthDayFormatter = formatter("dMMM")
    private static let monthDayYearFormatter = formatter("dMMMyyyy")
    private static let weekdayShortFormatter = formatter("EEE")
    private static let weekStartFormatter = formatter("MMMd")
    private static let weekEndFormatter = formatter("MMMdyyyy")

    static func time(_ date: Date) -> String { timeFormatter.string(from: date) }
    /// "Tue, Dec 15"
    static func shortDay(_ date: Date) -> String { shortDayFormatter.string(from: date) }
    /// "December 2026"
    static func monthTitle(_ date: Date) -> String { monthTitleFormatter.string(from: date) }
    /// The Month window's title from its first and last month: "December 2026", "February – March 2027",
    /// "December 2026 – January 2027".
    static func windowTitle(_ months: [Date]) -> String {
        guard let first = months.first else { return "" }
        guard let last = months.last, last != first else { return monthTitle(first) }
        let sameYear = Calendar.autoupdatingCurrent.isDate(first, equalTo: last, toGranularity: .year)
        return "\(sameYear ? monthName(first) : monthTitle(first)) – \(monthTitle(last))"
    }
    /// A Month cell's day: "17"; a month's first day "1 Jan", January's "1 Jan 2027".
    /// `full: false` leaves the year out, for a cell too narrow to hold it.
    static func monthCellDay(_ date: Date, calendar: Calendar, full: Bool = true) -> String {
        let day = calendar.component(.day, from: date)
        guard day == 1 else { return "\(day)" }
        return (full && calendar.component(.month, from: date) == 1 ? monthDayYearFormatter : monthDayFormatter).string(from: date)
    }
    /// "December", the stand-alone form (nominative where the language has cases)
    static func monthName(_ date: Date) -> String { monthNameFormatter.string(from: date) }
    static func weekdayShort(_ date: Date) -> String { weekdayShortFormatter.string(from: date) }

    /// "Dec 14 – Dec 20, 2026 · week 51"
    static func weekTitle(_ days: [Date], calendar: Calendar) -> String {
        guard let first = days.first, let last = days.last else { return "" }
        let week = calendar.component(.weekOfYear, from: first)
        return "\(weekStartFormatter.string(from: first)) – \(weekEndFormatter.string(from: last)) · week \(week)"
    }

    /// Short weekday names starting at the calendar's first weekday.
    static func weekdaySymbols(_ calendar: Calendar) -> [String] {
        let symbols = calendar.shortWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    static func days(from start: Date, to end: Date, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end)).day ?? 0
    }
    static func range(_ start: Date, _ end: Date) -> String { "\(time(start))–\(time(end))" }

    static func day(_ date: Date, now: Date) -> String {
        let calendar = Calendar.autoupdatingCurrent
        if calendar.isDate(date, inSameDayAs: now) { return "Today · \(weekdayFormatter.string(from: date))" }
        if let tomorrow = calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)),
           calendar.isDate(date, inSameDayAs: tomorrow) { return "Tomorrow · \(weekdayFormatter.string(from: date))" }
        return weekdayFormatter.string(from: date)
    }

    static func duration(from start: Date, to end: Date) -> String {
        let minutes = max(0, Int(end.timeIntervalSince(start) / 60))
        let hours = minutes / 60
        let rest = minutes % 60
        if hours == 0 { return "\(rest)m" }
        if rest == 0 { return "\(hours)h" }
        return "\(hours)h \(rest)m"
    }

    static func color(_ hex: String) -> Color {
        let clean = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        guard clean.count == 6, let value = Int(clean, radix: 16) else { return Color.tingMuted }
        return Color(red: Double((value >> 16) & 0xFF) / 255,
                     green: Double((value >> 8) & 0xFF) / 255,
                     blue: Double(value & 0xFF) / 255)
    }
}
