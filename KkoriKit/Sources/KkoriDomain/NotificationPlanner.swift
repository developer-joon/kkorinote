import Foundation

public struct PlannedNotification: Hashable, Sendable {
    public enum Kind: String, Sendable { case dose, vaccination, appointment, refill, reminder }

    /// 알림 요청 식별자. 같은 대상·시각이면 같은 값이어야 재등록 시 중복되지 않는다.
    public var id: String
    public var fireDate: Date
    public var kind: Kind
    public var title: String
    public var body: String
    /// 알림을 탭했을 때 열 대상(투약 일정, 접종 기록, 예약 등).
    public var targetID: UUID
    public var timeSensitive: Bool
    /// 알림 액션 처리에 필요한 값(투약 이벤트 ID 등). 개인정보를 넣지 않는다.
    public var userInfo: [String: String]

    public init(id: String, fireDate: Date, kind: Kind, title: String, body: String, targetID: UUID,
                timeSensitive: Bool = false, userInfo: [String: String] = [:]) {
        self.id = id
        self.fireDate = fireDate
        self.kind = kind
        self.title = title
        self.body = body
        self.targetID = targetID
        self.timeSensitive = timeSensitive
        self.userInfo = userInfo
    }
}

/// iOS 대기 알림 64개 한도 안에서 가까운 알림만 등록한다 (FR-NTF-05).
public enum NotificationPlanner {
    public static let defaultLimit = 60

    public static func select(_ all: [PlannedNotification], now: Date, limit: Int = defaultLimit) -> [PlannedNotification] {
        Array(all.filter { $0.fireDate > now }.sorted { $0.fireDate < $1.fireDate }.prefix(limit))
    }
}
