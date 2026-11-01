import Foundation
import Testing
@testable import KkoriDomain

/// 기타 측정값 그래프 (FR-WGT-07).
struct MeasurementSeriesTests {
    func sample(_ day: Int, _ name: String, _ value: Double, _ unit: String, id: UUID = UUID()) -> MeasurementSeries.Sample {
        .init(id: id, date: Date(timeIntervalSince1970: Double(day) * 86_400), measurement: .init(name: name, value: value, unit: unit))
    }

    @Test func emptyInputHasNoSeries() {
        #expect(MeasurementSeries.group([]).isEmpty)
    }

    @Test func groupsSameNameIgnoringCaseAndSpaces() {
        let series = MeasurementSeries.group([sample(1, "혈당", 90, "mg/dL"), sample(2, " 혈당 ", 110, "mg/dL"), sample(3, "BUN", 30, "mg/dL"), sample(4, "bun", 28, "mg/dL")])
        #expect(series.count == 2)
        #expect(Set(series.map(\.points.count)) == [2])
    }

    @Test func differentUnitsAreSeparateSeries() {
        let series = MeasurementSeries.group([sample(1, "체온", 38.5, "°C"), sample(2, "체온", 101.3, "°F")])
        #expect(series.count == 2)
    }

    @Test func pointsAreSortedOldestFirst() {
        let series = MeasurementSeries.group([sample(5, "혈당", 120, "mg/dL"), sample(1, "혈당", 90, "mg/dL"), sample(3, "혈당", 100, "mg/dL")])
        #expect(series[0].points.map(\.value) == [90, 100, 120])
    }

    @Test func mostRecentlyMeasuredSeriesComesFirst() {
        let series = MeasurementSeries.group([sample(1, "혈당", 90, "mg/dL"), sample(9, "BUN", 30, "mg/dL"), sample(5, "혈당", 95, "mg/dL")])
        #expect(series.map(\.name) == ["BUN", "혈당"])
    }

    @Test func displayNameUsesLatestSpelling() {
        let series = MeasurementSeries.group([sample(1, "bun", 30, "mg/dL"), sample(2, "BUN", 28, "mg/dL")])
        #expect(series[0].name == "BUN")
    }

    @Test func identifierIsStableAcrossSpelling() {
        let a = MeasurementSeries.group([sample(1, "BUN", 30, "mg/dL")])[0].id
        let b = MeasurementSeries.group([sample(1, " bun", 30, "mg/dL")])[0].id
        #expect(a == b)
    }

    @Test func sameTimeAndValueKeepsBothPointsWithDistinctIDs() {
        let a = UUID(), b = UUID()
        let series = MeasurementSeries.group([sample(1, "혈당", 90, "mg/dL", id: a), sample(1, "혈당", 90, "mg/dL", id: b)])
        #expect(series[0].points.count == 2)
        #expect(Set(series[0].points.map(\.id)) == [a, b])
    }

    @Test func unitSpellingIsNormalized() {
        let series = MeasurementSeries.group([sample(1, "혈당", 90, "mg/dL"), sample(2, "혈당", 95, " mg/dl ")])
        #expect(series.count == 1)
        #expect(series[0].unit == "mg/dl")
    }
}
