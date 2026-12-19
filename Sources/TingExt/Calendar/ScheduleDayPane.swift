import BobukUI
import SwiftUI
import CalendarCore

/// The cursor day's events beside the month and year grids. It can be empty; Tab focuses an event and
/// Space opens its details in place.
struct ScheduleDayPane: View {
    let date: Date
    let events: [ScheduleEvent]
    let focusedID: String?
    let detailsShown: Bool
    let onFocus: (String) -> Void
    @Environment(\.panelTextScale) private var scale

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 0) {
                Text(ScheduleFormat.shortDay(date)).scaledFont(size: 11.5, weight: .semibold)
                Text(" · \(events.count) event\(events.count == 1 ? "" : "s")")
                    .scaledFont(size: 11.5).foregroundStyle(Color.tingMuted)
            }
            if events.isEmpty {
                VStack(spacing: 2) {
                    Text("No events").scaledFont(size: 12)
                    Text("free all day").scaledFont(size: 11).foregroundStyle(Color.tingMuted)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.vertical) {
                        VStack(alignment: .leading, spacing: 2) {
                            ForEach(events) { event in
                                let focused = event.id == focusedID
                                // Travel on the day the event starts; a copy on a later day has none.
                                if event.travelTime > 0, Calendar.autoupdatingCurrent.isDate(event.start, inSameDayAs: date) {
                                    ScheduleDayPaneTravelRow(event: event)
                                }
                                ScheduleDayPaneRow(event: event, focused: focused) { onFocus(event.id) }
                                    .id(event.id)
                                if focused && detailsShown {
                                    ScheduleEventDetails(event: event).padding(.leading, 14).padding(.bottom, 6)
                                }
                            }
                        }
                    }
                    .scrollIndicators(.automatic)
                    .onChange(of: focusedID) {
                        if let focusedID { proxy.scrollTo(focusedID) }
                    }
                }
            }
        }
        .padding(.leading, 12)
        .frame(width: 210 * scale, alignment: .topLeading)
        .frame(maxHeight: .infinity, alignment: .top)
        .overlay(alignment: .leading) {
            Rectangle().fill(Color.tingStroke.opacity(0.6)).frame(width: 0.75)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Events on \(ScheduleFormat.shortDay(date))")
    }
}

/// As Day's travel row: the label in the event's color, and a hatched bar down to the event's bar.
private struct ScheduleDayPaneTravelRow: View {
    let event: ScheduleEvent

    var body: some View {
        ScheduleTravelLabel(event: event, size: ScheduleType.time)
            // Under the event's title: its bar's 4 points and the row's 8-point gap.
            .padding(.leading, 12)
            .padding(.vertical, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            // Through the stack spacing and the event row's top padding, to the top of its bar.
            .background(alignment: .leading) {
                ScheduleTravelBar(color: ScheduleFormat.color(event.calendarColorHex))
                    .frame(width: 4)
                    .padding(.bottom, -(3 + 2 + 4))
                    .accessibilityHidden(true)
            }
            .padding(.horizontal, 6)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Travel to \(event.title), \(ScheduleFormat.duration(from: event.busyStart, to: event.start))")
    }
}

private struct ScheduleDayPaneRow: View {
    let event: ScheduleEvent
    let focused: Bool
    let onFocus: () -> Void
    @Environment(\.panelTextScale) private var scale

    var body: some View {
        Button(action: onFocus) {
            HStack(alignment: .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 2).fill(ScheduleFormat.color(event.calendarColorHex))
                    .frame(width: 4, height: 26 * scale)
                VStack(alignment: .leading, spacing: 1) {
                    Text(event.title).scaledFont(size: 12, weight: focused ? .semibold : .regular).lineLimit(2)
                    Text(subtitle).scaledFont(size: ScheduleType.time, design: .monospaced).foregroundStyle(Color.tingMuted).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 6).fill(focused ? Color.tingAmber.opacity(0.16) : .clear))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(focused ? Color.tingAmber.opacity(0.5) : .clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .focusable(false)
        .accessibilityLabel([event.title, subtitle].joined(separator: ", "))
        .accessibilityAddTraits(focused ? .isSelected : [])
    }

    private var subtitle: String {
        let time = event.isAllDay ? "all day" : ScheduleFormat.range(event.start, event.end)
        return [time, event.meeting?.platform.title].compactMap { $0 }.joined(separator: " · ")
    }
}

/// What Space shows for the focused event. Notes never leave the service, so there are none here.
struct ScheduleEventDetails: View {
    let event: ScheduleEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            row("Time", event.isAllDay ? "All day" : ScheduleFormat.range(event.start, event.end))
            if event.travelTime > 0 {
                ScheduleTravelLabel(event: event, size: ScheduleType.time).padding(.leading, 64)
            }
            row("Calendar", event.calendarTitle)
            if let location = event.location { row("Where", location) }
            if let rsvp = event.rsvp { row("RSVP", rsvp.title) }
            if !event.isBusy { row("Shows as", "Free") }
            Text(event.meeting.map { "↩ join \($0.platform.title)" } ?? "No meeting link")
                .scaledFont(size: 10.5).foregroundStyle(event.meeting == nil ? Color.tingMuted : Color.tingAmber)
                .padding(.top, 2)
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label).scaledFont(size: 10.5).foregroundStyle(Color.tingMuted).frame(width: 58, alignment: .leading)
            Text(value).scaledFont(size: 10.5).lineLimit(2)
        }
    }
}
