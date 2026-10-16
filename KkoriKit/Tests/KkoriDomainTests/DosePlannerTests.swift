import Foundation
import Testing
@testable import KkoriDomain

struct DosePlannerTests {
    let seoul = TimeZone(identifier: "Asia/Seoul")!

    func date(_ h: Int, _ m: Int, day: Int = 14) -> Date {
        Calendar.gregorian(seoul).date(from: DateComponents(year: 2026, month: 10, day: day, hour: h, minute: m))!
    }

    var spec: DoseScheduleSpec {
        DoseScheduleSpec(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!,
                         rule: .daily(times: [.init(hour: 8, minute: 0), .init(hour: 20, minute: 0)]),
                         startDate: .init(year: 2026, month: 10, day: 1), endDate: nil, timeZone: seoul)
    }

    var today: DateInterval { DateInterval(start: date(0, 0), end: date(0, 0, day: 15)) }

    @Test func pendingBeforeGraceThenLate() {
        let items = DosePlanner.items(for: spec, in: today, recorded: [:], now: date(8, 20))
        #expect(items.map(\.state) == [.pending, .pending])
        let late = DosePlanner.items(for: spec, in: today, recorded: [:], now: date(8, 31))
        #expect(late.map(\.state) == [.late, .pending])
    }

    @Test func recordedStatusWins() {
        let morning = DoseEventID.make(scheduleID: spec.id, scheduledAt: date(8, 0))
        let items = DosePlanner.items(for: spec, in: today, recorded: [morning: .done], now: date(21, 0))
        #expect(items.map(\.state) == [.done, .late])
        #expect(items.first?.eventID == morning)
    }

    @Test func skippedIsNotLate() {
        let evening = DoseEventID.make(scheduleID: spec.id, scheduledAt: date(20, 0))
        let items = DosePlanner.items(for: spec, in: today, recorded: [evening: .skipped], now: date(23, 0))
        #expect(items.last?.state == .skipped)
    }

    @Test func remainingStockDays() {
        // 1회 1정, 하루 2회, 남은 9정 → 4일분.
        #expect(DosePlanner.remainingDays(stock: 9, doseAmount: 1, dosesPerDay: 2) == 4)
        #expect(DosePlanner.remainingDays(stock: 9, doseAmount: 0, dosesPerDay: 2) == nil)
    }

    @Test func dosesPerDayForRules() {
        #expect(DosePlanner.averageDosesPerDay(.daily(times: [.init(hour: 8, minute: 0), .init(hour: 20, minute: 0)])) == 2)
        #expect(DosePlanner.averageDosesPerDay(.weekly(weekdays: [2, 5], times: [.init(hour: 8, minute: 0)])) == 2.0 / 7)
        #expect(DosePlanner.averageDosesPerDay(.everyNHours(interval: 8, start: .init(hour: 6, minute: 0))) == 3)
        #expect(DosePlanner.averageDosesPerDay(.asNeeded) == 0)
    }
}
