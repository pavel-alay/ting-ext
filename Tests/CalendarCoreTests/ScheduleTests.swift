import Foundation
import Testing
@testable import CalendarCore

@Suite struct SchedulePlannerTests {
    private var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }

    private func date(_ hour: Int, _ minute: Int = 0, day: Int = 1) -> Date {
        calendar.date(from: DateComponents(year: 2026, month: 6, day: day, hour: hour, minute: minute))!
    }

    private func event(_ id: String, _ start: Date, _ end: Date, allDay: Bool = false, busy: Bool = true) -> ScheduleEvent {
        ScheduleEvent(id: id, calendarID: "work", calendarTitle: "Work", title: id,
                      start: start, end: end, isAllDay: allDay, isBusy: busy)
    }

    @Test func calendarURLOpensEventKitItemInCalendar() {
        var review = event("review", date(9), date(10))
        #expect(review.calendarURL == nil)
        review.calendarItemID = "3199FFD1-CAFE-4E1A-9E0B-DC5EF3D9C1AB"
        #expect(review.calendarURL?.absoluteString == "ical://ekevent/3199FFD1-CAFE-4E1A-9E0B-DC5EF3D9C1AB")
    }

    @Test func travelTimeIsBusyBeforeTheEvent() {
        var review = event("Review", date(13), date(14))
        review.travelTime = 30 * 60
        let events = [event("Standup", date(9), date(10)), review]
        let morning = SchedulePlanner.plan(events: events, now: date(10, 15), calendar: calendar, dayCount: 1)
        #expect(morning.days[0].freeSlots == [ScheduleFreeSlot(start: date(10, 15), end: date(12, 30))])
        #expect(morning.availability == .free(until: date(12, 30)))
        let onTheWay = SchedulePlanner.plan(events: events, now: date(12, 45), calendar: calendar, dayCount: 1)
        #expect(onTheWay.availability == .busy(review))
        #expect(review.busyStart == date(12, 30))
        let allDay = ScheduleEvent(id: "a", calendarID: "c", calendarTitle: "C", title: "a", start: date(0),
                                   end: date(0, day: 2), isAllDay: true, travelTime: 600)
        #expect(allDay.busyStart == date(0))
        #expect(ScheduleEvent(id: "n", calendarID: "c", calendarTitle: "C", title: "n", start: date(9), end: date(10),
                              travelTime: -5).travelTime == 0)
    }

    @Test func groupsEventsAndMergesBusyTimeIntoFreeSlots() {
        let now = date(8)
        let events = [
            event("All day", date(0), date(0, day: 2), allDay: true, busy: false),
            event("Standup", date(9), date(10)),
            event("Overlap", date(9, 30), date(11)),
            event("Optional", date(11, 30), date(12), busy: false),
            event("Review", date(13), date(14)),
        ]
        let plan = SchedulePlanner.plan(events: events, now: now, calendar: calendar, dayCount: 2)
        #expect(plan.days.count == 2)
        #expect(plan.days[0].events.map(\.id) == ["All day", "Standup", "Overlap", "Optional", "Review"])
        #expect(plan.days[0].freeSlots == [
            ScheduleFreeSlot(start: date(8), end: date(9)),
            ScheduleFreeSlot(start: date(11), end: date(13)),
        ])
        #expect(plan.availability == .free(until: date(9)))
    }

    @Test func rowsFollowPlannerOrderWithFreeSlotsMergedIn() {
        let now = date(8)
        // Same start times and several all-day events: rows must match `events` order, not row IDs.
        let events = [
            event("z-holiday", date(0), date(0, day: 2), allDay: true, busy: false),
            event("a-birthday", date(0), date(0, day: 2), allDay: true, busy: false),
            event("b-long", date(10), date(12)),
            event("c-short", date(10), date(11)),
        ]
        let day = SchedulePlanner.plan(events: events, now: now, calendar: calendar, dayCount: 1).days[0]
        let order = day.rows.map { row -> String in
            switch row {
            case .event(let event): event.id
            case .free(let slot): "free \(calendar.component(.hour, from: slot.start))"
            }
        }
        #expect(order == ["a-birthday", "z-holiday", "free 8", "c-short", "b-long"])
    }

    @Test func currentTimedEventWinsOverBusyAllDayEvent() {
        let allDay = event("Conference", date(0), date(0, day: 2), allDay: true)
        let meeting = event("Meeting", date(10), date(11))
        let plan = SchedulePlanner.plan(events: [allDay, meeting], now: date(10, 30), calendar: calendar)
        #expect(plan.availability == .busy(meeting))
        #expect(plan.days[0].freeSlots.isEmpty)
    }

    @Test func futureDaysShowOnlyGapsBetweenBusyEvents() {
        let events = [event("Morning", date(9, day: 2), date(10, day: 2)),
                      event("Afternoon", date(14, day: 2), date(15, day: 2))]
        let plan = SchedulePlanner.plan(events: events, now: date(8), calendar: calendar, dayCount: 2)
        #expect(plan.days[0].freeSlots.isEmpty)
        #expect(plan.days[1].freeSlots == [ScheduleFreeSlot(start: date(10, day: 2), end: date(14, day: 2))])
        #expect(plan.availability == .free(until: nil))
    }

    @Test func futureStartListsDaysFromStartAndKeepsAvailabilityAboutNow() {
        let now = date(8)
        let events = [event("now", date(7), date(9)), event("later", date(10, day: 3), date(11, day: 3))]
        let plan = SchedulePlanner.plan(events: events, now: now, calendar: calendar, dayCount: 2, start: date(15, day: 3))
        #expect(plan.days.map { calendar.component(.day, from: $0.date) } == [3, 4])
        #expect(plan.days[0].events.map(\.id) == ["later"])
        #expect(plan.availability == .busy(events[0]))
    }

    @Test func pastStartShowsWholeDayGapsAndTodayFromNow() {
        let now = date(12, day: 2)
        let events = [event("a", date(9), date(10)), event("b", date(11), date(12)),
                      event("c", date(9, day: 2), date(10, day: 2)), event("d", date(14, day: 2), date(15, day: 2))]
        let plan = SchedulePlanner.plan(events: events, now: now, calendar: calendar, dayCount: 2, start: date(0))
        #expect(plan.days[0].freeSlots == [ScheduleFreeSlot(start: date(10), end: date(11))])
        #expect(plan.days[1].freeSlots == [ScheduleFreeSlot(start: now, end: date(14, day: 2))])
    }

    @Test func nilStartMatchesTodayStart() {
        let now = date(8)
        let events = [event("a", date(9), date(10)), event("b", date(9, day: 2), date(10, day: 2))]
        #expect(SchedulePlanner.plan(events: events, now: now, calendar: calendar)
            == SchedulePlanner.plan(events: events, now: now, calendar: calendar, start: date(23)))
    }
}
