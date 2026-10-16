import Foundation

/// 기록의 최소 변경 추적: 시각·수정자·변경 필드명만 보관한다(값 이력 없음, FEATURE_SPEC §0.2).
public struct ChangeLogItem: Codable, Hashable, Sendable {
    public var at: Date
    public var by: String?
    public var fields: [String]

    public init(at: Date, by: String?, fields: [String]) {
        self.at = at
        self.by = by
        self.fields = fields
    }
}

public enum ChangeLog {
    public static let capacity = 20

    /// 새 항목을 덧붙이고 최근 `capacity`개만 남긴다.
    public static func appending(_ item: ChangeLogItem, to log: [ChangeLogItem]) -> [ChangeLogItem] {
        Array((log + [item]).suffix(capacity))
    }
}
