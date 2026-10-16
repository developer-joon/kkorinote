import Foundation
import Testing
@testable import KkoriDomain

struct ScheduleCalculatorTests {
    let seoul = TimeZone(identifier: "Asia/Seoul")!
    let newYork = TimeZone(identifier: "America/New_York")!

    func date(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int, _ tz: TimeZone) -> Date {
        Calendar.gregorian(tz).date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi))!
    }

    func spec(_ rule: RecurrenceRule, start: LocalDate, end: LocalDate? = nil, tz: TimeZone) -> DoseScheduleSpec {
        DoseScheduleSpec(id: UUID(), rule: rule, startDate: start, endDate: end, timeZone: tz)
    }

    @Test func dailyTwiceForThreeDays() {
        let s = spec(.daily(times: [.init(hour: 20, minute: 0), .init(hour: 8, minute: 0)]),
                     start: .init(year: 2026, month: 10, day: 14), tz: seoul)
        let window = DateInterval(start: date(2026, 10, 14, 0, 0, seoul), end: date(2026, 10, 17, 0, 0, seoul))
        let result = ScheduleCalculator.occurrences(s, in: window)
        #expect(result.count == 6)
        #expect(result.first == date(2026, 10, 14, 8, 0, seoul))
        #expect(result.last == date(2026, 10, 16, 20, 0, seoul))
        #expect(result == result.sorted())
    }

    @Test func respectsStartAndInclusiveEndDate() {
        let s = spec(.daily(times: [.init(hour: 9, minute: 0)]),
                     start: .init(year: 2026, month: 10, day: 15), end: .init(year: 2026, month: 10, day: 16), tz: seoul)
        let window = DateInterval(start: date(2026, 10, 10, 0, 0, seoul), end: date(2026, 10, 30, 0, 0, seoul))
        #expect(ScheduleCalculator.occurrences(s, in: window) == [date(2026, 10, 15, 9, 0, seoul), date(2026, 10, 16, 9, 0, seoul)])
    }

    @Test func weeklyOnMondayAndThursday() {
        // 2026-10-12 is a Monday. Weekday numbers follow Calendar: 1 = Sunday.
        let s = spec(.weekly(weekdays: [2, 5], times: [.init(hour: 7, minute: 30)]),
                     start: .init(year: 2026, month: 10, day: 12), tz: seoul)
        let window = DateInterval(start: date(2026, 10, 12, 0, 0, seoul), end: date(2026, 10, 19, 0, 0, seoul))
        #expect(ScheduleCalculator.occurrences(s, in: window) == [date(2026, 10, 12, 7, 30, seoul), date(2026, 10, 15, 7, 30, seoul)])
    }

    @Test func everyThirdDayAnchoredOnStartDate() {
        let s = spec(.everyNDays(interval: 3, times: [.init(hour: 10, minute: 0)]),
                     start: .init(year: 2026, month: 10, day: 1), tz: seoul)
        let window = DateInterval(start: date(2026, 10, 5, 0, 0, seoul), end: date(2026, 10, 11, 0, 0, seoul))
        #expect(ScheduleCalculator.occurrences(s, in: window) == [date(2026, 10, 7, 10, 0, seoul), date(2026, 10, 10, 10, 0, seoul)])
    }

    @Test func everyEightHoursIsAbsoluteInterval() {
        let s = spec(.everyNHours(interval: 8, start: .init(hour: 6, minute: 0)),
                     start: .init(year: 2026, month: 10, day: 14), tz: seoul)
        let window = DateInterval(start: date(2026, 10, 14, 0, 0, seoul), end: date(2026, 10, 15, 0, 0, seoul))
        #expect(ScheduleCalculator.occurrences(s, in: window) == [
            date(2026, 10, 14, 6, 0, seoul), date(2026, 10, 14, 14, 0, seoul), date(2026, 10, 14, 22, 0, seoul),
        ])
    }

    @Test func asNeededHasNoOccurrences() {
        let s = spec(.asNeeded, start: .init(year: 2026, month: 10, day: 14), tz: seoul)
        let window = DateInterval(start: date(2026, 10, 14, 0, 0, seoul), end: date(2026, 10, 20, 0, 0, seoul))
        #expect(ScheduleCalculator.occurrences(s, in: window).isEmpty)
    }

    @Test func springForwardNonexistentTimeMovesToNextValidTime() {
        // 2026-03-08 02:30 does not exist in New York; FR-MED edge case → 03:00 EDT.
        let s = spec(.daily(times: [.init(hour: 2, minute: 30)]), start: .init(year: 2026, month: 3, day: 8), tz: newYork)
        let window = DateInterval(start: date(2026, 3, 8, 0, 0, newYork), end: date(2026, 3, 9, 0, 0, newYork))
        let result = ScheduleCalculator.occurrences(s, in: window)
        #expect(result == [date(2026, 3, 8, 3, 0, newYork)])
    }

    @Test func fallBackRepeatedTimeUsesFirstOccurrence() {
        // 2026-11-01 01:30 happens twice in New York; use the first (EDT, UTC-4) one.
        let s = spec(.daily(times: [.init(hour: 1, minute: 30)]), start: .init(year: 2026, month: 11, day: 1), tz: newYork)
        let window = DateInterval(start: date(2026, 11, 1, 0, 0, newYork), end: date(2026, 11, 2, 0, 0, newYork))
        let result = ScheduleCalculator.occurrences(s, in: window)
        #expect(result.count == 1)
        let utc = TimeZone(identifier: "UTC")!
        #expect(result.first == date(2026, 11, 1, 5, 30, utc))
    }

    @Test func resultDoesNotDependOnDeviceTimeZone() {
        // Pet lives in Seoul; a caregiver travelling in New York must get the same absolute instants (ADR-0006).
        let s = spec(.daily(times: [.init(hour: 8, minute: 0)]), start: .init(year: 2026, month: 10, day: 14), tz: seoul)
        let window = DateInterval(start: date(2026, 10, 14, 0, 0, seoul), end: date(2026, 10, 15, 0, 0, seoul))
        #expect(ScheduleCalculator.occurrences(s, in: window) == [date(2026, 10, 13, 23, 0, TimeZone(identifier: "UTC")!)])
    }
}

struct DoseEventIDTests {
    @Test func sameInputsGiveSameID() {
        let schedule = UUID()
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(DoseEventID.make(scheduleID: schedule, scheduledAt: at) == DoseEventID.make(scheduleID: schedule, scheduledAt: at))
    }

    @Test func differentTimesOrSchedulesGiveDifferentIDs() {
        let schedule = UUID()
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        let a = DoseEventID.make(scheduleID: schedule, scheduledAt: at)
        #expect(a != DoseEventID.make(scheduleID: schedule, scheduledAt: at.addingTimeInterval(60)))
        #expect(a != DoseEventID.make(scheduleID: UUID(), scheduledAt: at))
    }

    @Test func subSecondJitterDoesNotChangeID() {
        let schedule = UUID()
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(DoseEventID.make(scheduleID: schedule, scheduledAt: at) ==
                DoseEventID.make(scheduleID: schedule, scheduledAt: at.addingTimeInterval(0.4)))
    }
}
