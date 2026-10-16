import Foundation

public enum ScheduleCalculator {
    /// `interval`(시작 포함, 끝 미포함) 안의 예정 투약 시각을 오름차순으로 반환한다.
    ///
    /// 벽시계 시각은 일정의 시간대에서 해석한다. DST로 존재하지 않는 시각은 다음 유효 시각으로,
    /// 두 번 나타나는 시각은 첫 번째로 정한다.
    public static func occurrences(_ spec: DoseScheduleSpec, in interval: DateInterval) -> [Date] {
        let calendar = Calendar.gregorian(spec.timeZone)
        let firstDay = max(spec.startDate, LocalDate(interval.start, in: spec.timeZone))
        var lastDay = LocalDate(interval.end, in: spec.timeZone)
        if let end = spec.endDate { lastDay = min(lastDay, end) }
        guard firstDay <= lastDay else { return [] }

        let dates: [Date]
        switch spec.rule {
        case .asNeeded:
            return []
        case .daily(let times):
            dates = wallClockDates(from: firstDay, through: lastDay, times: times, calendar: calendar) { _ in true }
        case .weekly(let weekdays, let times):
            dates = wallClockDates(from: firstDay, through: lastDay, times: times, calendar: calendar) { day in
                weekdays.contains(calendar.component(.weekday, from: day.startOfDay(in: spec.timeZone)))
            }
        case .everyNDays(let n, let times):
            let step = max(n, 1)
            dates = wallClockDates(from: firstDay, through: lastDay, times: times, calendar: calendar) { day in
                daysBetween(spec.startDate, day) % step == 0
            }
        case .everyNHours(let n, let start):
            dates = hourlyDates(spec: spec, everyHours: max(n, 1), start: start, through: lastDay, interval: interval, calendar: calendar)
        }
        return dates.filter { $0 >= interval.start && $0 < interval.end }.sorted()
    }

    private static func wallClockDates(
        from first: LocalDate, through last: LocalDate, times: [LocalTime],
        calendar: Calendar, include: (LocalDate) -> Bool
    ) -> [Date] {
        var result: [Date] = []
        var day = first
        while day <= last {
            if include(day) {
                let midnight = day.startOfDay(in: calendar.timeZone)
                for time in Set(times) {
                    if let date = calendar.date(
                        bySettingHour: time.hour, minute: time.minute, second: 0, of: midnight,
                        matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward
                    ) {
                        result.append(date)
                    }
                }
            }
            day = day.adding(days: 1)
        }
        return result
    }

    private static func hourlyDates(
        spec: DoseScheduleSpec, everyHours n: Int, start: LocalTime, through last: LocalDate,
        interval: DateInterval, calendar: Calendar
    ) -> [Date] {
        guard let anchor = wallClockDates(from: spec.startDate, through: spec.startDate, times: [start], calendar: calendar, include: { _ in true }).first
        else { return [] }
        let step = TimeInterval(n * 3600)
        let skip = max(0, Int((interval.start.timeIntervalSince(anchor) / step).rounded(.up)))
        var result: [Date] = []
        var date = anchor.addingTimeInterval(Double(skip) * step)
        while date < interval.end, LocalDate(date, in: spec.timeZone) <= last {
            result.append(date)
            date = date.addingTimeInterval(step)
        }
        return result
    }

    static func daysBetween(_ a: LocalDate, _ b: LocalDate) -> Int {
        let utc = TimeZone(identifier: "UTC")!
        return Calendar.gregorian(utc).dateComponents([.day], from: a.startOfDay(in: utc), to: b.startOfDay(in: utc)).day!
    }
}
