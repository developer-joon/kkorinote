import Foundation

/// 체중 단위. 저장은 입력 단위 그대로, 표시는 사용자 단위로 변환한다 (FR-WGT-02).
public enum WeightUnit: String, Codable, CaseIterable, Sendable {
    case kg, g, lb

    private var gramsPerUnit: Double {
        switch self {
        case .kg: 1000
        case .g: 1
        case .lb: 453.592_37
        }
    }

    public func convert(_ value: Double, to target: WeightUnit) -> Double {
        value * gramsPerUnit / target.gramsPerUnit
    }

    public var fractionDigits: Int {
        switch self {
        case .kg: 2
        case .lb: 1
        case .g: 0
        }
    }

    public var symbol: String { rawValue }

    public func format(_ value: Double, locale: Locale = .current) -> String {
        let number = value.formatted(
            .number.precision(.fractionLength(fractionDigits)).locale(locale)
        )
        return "\(number) \(symbol)"
    }
}
