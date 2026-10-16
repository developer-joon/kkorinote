import Foundation

public enum Entitlement: String, Codable, Sendable {
    case free, pro
}

public enum PetStatus: String, Codable, Sendable {
    case active, memorial
}

/// 무료 한도 (MONETIZATION §2). 한도는 새로 만드는 것에만 적용하고 기존 데이터는 잠그지 않는다.
public enum FreeTierPolicy {
    public static let activePetLimit = 1
    public static let attachmentLimit = 30
    public static let chartWindowDays = 90
    public static let freeReportDays = 30

    /// 추모 모드 반려동물은 한도에서 제외한다 (FR-PET-06).
    public static func activeCount(_ statuses: [PetStatus]) -> Int {
        statuses.filter { $0 == .active }.count
    }

    public static func canAddPet(activePets: Int, entitlement: Entitlement) -> Bool {
        entitlement == .pro || activePets < activePetLimit
    }

    public static func canAddAttachment(existing: Int, entitlement: Entitlement) -> Bool {
        entitlement == .pro || existing < attachmentLimit
    }

    /// 그래프 표시 시작 시각. Pro는 제한 없음(nil).
    public static func chartWindowStart(now: Date, entitlement: Entitlement) -> Date? {
        entitlement == .pro ? nil : now.addingTimeInterval(-Double(chartWindowDays) * 86_400)
    }
}
