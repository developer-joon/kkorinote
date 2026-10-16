import Foundation

/// 체중 추세 (FR-WGT-03/05). 원인 추정이나 진단을 하지 않고 변화량만 계산한다.
public enum WeightTrend {
    public struct Point: Hashable, Sendable {
        public var date: Date
        public var kilograms: Double
        /// 사용자가 그래프에서 제외한 이상치.
        public var excluded: Bool

        public init(date: Date, kilograms: Double, excluded: Bool) {
            self.date = date
            self.kilograms = kilograms
            self.excluded = excluded
        }
    }

    public struct Change: Equatable, Sendable {
        public var kilograms: Double
        public var percent: Double
    }

    public static let notableWindowDays = 30
    public static let notablePercent = 10.0

    /// 기간의 첫 값 대비 마지막 값 변화. 제외된 값은 쓰지 않는다.
    public static func change(_ points: [Point]) -> Change? {
        let included = points.filter { !$0.excluded }.sorted { $0.date < $1.date }
        guard let first = included.first, let last = included.last, included.count >= 2, first.kilograms > 0 else { return nil }
        let delta = last.kilograms - first.kilograms
        return Change(kilograms: delta, percent: delta / first.kilograms * 100)
    }

    /// 최근 30일 안에서 ±10% 이상 변했으면 "관찰 필요" 중립 안내를 띄운다.
    public static func hasNotableChange(_ points: [Point], now: Date) -> Bool {
        let start = now.addingTimeInterval(-Double(notableWindowDays) * 86_400)
        guard let change = change(points.filter { $0.date >= start && $0.date <= now }) else { return false }
        return abs(change.percent) >= notablePercent
    }
}
