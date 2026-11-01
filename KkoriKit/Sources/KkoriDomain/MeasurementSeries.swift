import Foundation

/// 기타 측정값(혈당, 신장 수치 등) 그래프용 묶음 (FR-WGT-07). 이름과 단위(대소문자·앞뒤 공백 무시)가 같은 값끼리 한 계열이 된다.
public enum MeasurementSeries {
    public struct Sample: Sendable {
        /// 원본 기록 id. 같은 시각·같은 값의 기록이 여러 개여도 점을 구분한다.
        public var id: UUID
        public var date: Date
        public var measurement: EntryPayload.Measurement

        public init(id: UUID, date: Date, measurement: EntryPayload.Measurement) {
            self.id = id
            self.date = date
            self.measurement = measurement
        }
    }

    public struct Point: Hashable, Sendable, Identifiable {
        public var id: UUID
        public var date: Date
        public var value: Double
    }

    public struct Series: Hashable, Sendable, Identifiable {
        /// 정규화한 이름 + 단위. 표기가 달라도 같은 계열이면 같다.
        public var id: String
        /// 가장 최근 기록의 표기.
        public var name: String
        public var unit: String
        /// 오래된 것부터.
        public var points: [Point]
    }

    /// 가장 최근에 측정한 계열부터 반환한다.
    public static func group(_ samples: [Sample]) -> [Series] {
        let grouped = Dictionary(grouping: samples) { key(name: $0.measurement.name, unit: $0.measurement.unit) }
        return grouped.compactMap { id, items -> Series? in
            let sorted = items.sorted { $0.date < $1.date }
            guard let latest = sorted.last else { return nil }
            return Series(
                id: id,
                name: latest.measurement.name.trimmingCharacters(in: .whitespacesAndNewlines),
                unit: latest.measurement.unit.trimmingCharacters(in: .whitespacesAndNewlines),
                points: sorted.map { Point(id: $0.id, date: $0.date, value: $0.measurement.value) })
        }
        .sorted { ($0.points.last?.date ?? .distantPast) > ($1.points.last?.date ?? .distantPast) }
    }

    static func key(name: String, unit: String) -> String {
        "\(name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())|\(unit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())"
    }
}
