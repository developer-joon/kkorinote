import Foundation
import Testing
@testable import KkoriDomain

struct HomeSummaryTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    let today = LocalDate(year: 2026, month: 12, day: 15)

    @Test func upcomingWindowIncludesNowThroughExactlySevenDays() {
        #expect(UpcomingWindow.contains(now, now: now))
        #expect(UpcomingWindow.contains(now.addingTimeInterval(7 * 86_400), now: now))
        #expect(!UpcomingWindow.contains(now.addingTimeInterval(7 * 86_400 + 60), now: now))
    }

    @Test func upcomingWindowExcludesPastItems() {
        #expect(!UpcomingWindow.contains(now.addingTimeInterval(-60), now: now))
    }

    @Test func daysTogetherCountsAdoptionDayAsDayOne() {
        #expect(HomeSummary.daysTogether(adoption: today, today: today) == 1)
        #expect(HomeSummary.daysTogether(adoption: today.adding(days: -9), today: today) == 10)
        #expect(HomeSummary.daysTogether(adoption: LocalDate(year: 2025, month: 12, day: 15), today: today) == 366)
    }

    @Test func daysTogetherIsHiddenWithoutPastAdoptionDate() {
        #expect(HomeSummary.daysTogether(adoption: nil, today: today) == nil)
        #expect(HomeSummary.daysTogether(adoption: today.adding(days: 1), today: today) == nil)
    }

    @Test func todayCountsKeepsDailyCareKindsInFixedOrder() {
        let counts = HomeSummary.todayCounts([.walk, .meal, .meal, .note, .potty])
        #expect(counts.map(\.kind) == [.meal, .walk, .potty])
        #expect(counts.map(\.count) == [2, 1, 1])
        #expect(HomeSummary.todayCounts([]).isEmpty)
    }
}
