import Foundation

/// 투약 반복 규칙 (FR-MED-02). 요일 번호는 `Calendar` 규칙을 따른다: 1 = 일요일 … 7 = 토요일.
public enum RecurrenceRule: Codable, Hashable, Sendable {
    case daily(times: [LocalTime])
    case weekly(weekdays: Set<Int>, times: [LocalTime])
    case everyNDays(interval: Int, times: [LocalTime])
    /// 시작일의 `start` 시각부터 절대 시간 간격으로 반복한다.
    case everyNHours(interval: Int, start: LocalTime)
    /// 필요 시 투약. 알림·예정 이벤트를 만들지 않는다.
    case asNeeded
}

/// 계산에 필요한 일정 정보. `timeZone`은 반려동물 거주 시간대다 (ADR-0006).
public struct DoseScheduleSpec: Hashable, Sendable {
    public var id: UUID
    public var rule: RecurrenceRule
    public var startDate: LocalDate
    /// 이 날짜를 포함해 끝난다.
    public var endDate: LocalDate?
    public var timeZone: TimeZone

    public init(id: UUID, rule: RecurrenceRule, startDate: LocalDate, endDate: LocalDate?, timeZone: TimeZone) {
        self.id = id
        self.rule = rule
        self.startDate = startDate
        self.endDate = endDate
        self.timeZone = timeZone
    }
}
