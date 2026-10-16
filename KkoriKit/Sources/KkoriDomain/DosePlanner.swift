import Foundation

/// 기록된 투약 상태.
public enum RecordedDoseStatus: String, Codable, Sendable {
    case done, skipped
}

/// "오늘 할 일"의 투약 한 건 (FR-MED-04).
public struct DoseItem: Hashable, Sendable {
    public enum State: Hashable, Sendable {
        case pending
        /// 예정 시각 + 30분이 지났지만 아직 기록이 없다. 상태는 여전히 미완료다.
        case late
        case done
        case skipped
    }

    public let scheduleID: UUID
    public let scheduledAt: Date
    public let eventID: UUID
    public let state: State
}

public enum DosePlanner {
    public static let lateGrace: TimeInterval = 30 * 60

    public static func items(
        for spec: DoseScheduleSpec, in interval: DateInterval, recorded: [UUID: RecordedDoseStatus], now: Date
    ) -> [DoseItem] {
        ScheduleCalculator.occurrences(spec, in: interval).map { scheduledAt in
            let eventID = DoseEventID.make(scheduleID: spec.id, scheduledAt: scheduledAt)
            let state: DoseItem.State
            switch recorded[eventID] {
            case .done: state = .done
            case .skipped: state = .skipped
            case nil: state = now.timeIntervalSince(scheduledAt) > lateGrace ? .late : .pending
            }
            return DoseItem(scheduleID: spec.id, scheduledAt: scheduledAt, eventID: eventID, state: state)
        }
    }

    /// 하루 평균 투약 횟수. 재고 계산용.
    public static func averageDosesPerDay(_ rule: RecurrenceRule) -> Double {
        switch rule {
        case .daily(let times): Double(Set(times).count)
        case .weekly(let weekdays, let times): Double(weekdays.count * Set(times).count) / 7
        case .everyNDays(let n, let times): Double(Set(times).count) / Double(max(n, 1))
        case .everyNHours(let n, _): 24 / Double(max(n, 1))
        case .asNeeded: 0
        }
    }

    /// 남은 재고로 버틸 수 있는 날 수 (FR-MED-08). 계산할 수 없으면 nil.
    public static func remainingDays(stock: Double, doseAmount: Double, dosesPerDay: Double) -> Int? {
        guard doseAmount > 0, dosesPerDay > 0 else { return nil }
        return Int((stock / doseAmount / dosesPerDay).rounded(.down))
    }
}
