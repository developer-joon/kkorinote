import Foundation
import Testing
@testable import KkoriDomain

struct WeightTrendTests {
    let now = Date(timeIntervalSince1970: 1_800_000_000)
    func point(_ daysAgo: Double, _ kg: Double, excluded: Bool = false) -> WeightTrend.Point {
        WeightTrend.Point(date: now.addingTimeInterval(-daysAgo * 86_400), kilograms: kg, excluded: excluded)
    }

    @Test func flagsTenPercentChangeWithinThirtyDays() {
        #expect(WeightTrend.hasNotableChange([point(25, 4.0), point(1, 4.45)], now: now))
        #expect(!WeightTrend.hasNotableChange([point(25, 4.0), point(1, 4.3)], now: now))
    }

    @Test func ignoresOlderPointsAndExcludedOutliers() {
        #expect(!WeightTrend.hasNotableChange([point(40, 3.0), point(1, 4.0)], now: now))
        #expect(!WeightTrend.hasNotableChange([point(20, 4.0), point(10, 9.0, excluded: true), point(1, 4.1)], now: now))
    }

    @Test func changeBetweenFirstAndLastIncludedPoint() {
        let change = WeightTrend.change([point(10, 4.0), point(5, 9.9, excluded: true), point(1, 4.2)])
        #expect(change.map { abs($0.kilograms - 0.2) < 0.0001 } == true)
        #expect(change.map { abs($0.percent - 5) < 0.0001 } == true)
        #expect(WeightTrend.change([point(1, 4.0)]) == nil)
    }
}
