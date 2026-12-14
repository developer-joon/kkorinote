import Foundation

/// 타임라인 "다가오는 일정"의 기간: 지금부터 `days`일 뒤 같은 시각까지(지난 일정은 뺀다).
public enum UpcomingWindow {
    public static func contains(_ date: Date, now: Date, days: Int = 7) -> Bool {
        now <= date && date <= now.addingTimeInterval(Double(days) * 86_400)
    }
}

/// 홈 큰 사진 헤더의 요약 문구에 쓰는 계산.
public enum HomeSummary {
    /// 입양일을 1일째로 센다. 입양일이 없거나 미래면 nil(줄을 숨긴다).
    public static func daysTogether(adoption: LocalDate?, today: LocalDate) -> Int? {
        guard let adoption, adoption <= today else { return nil }
        let utc = TimeZone(identifier: "UTC")!
        let days = Calendar.gregorian(utc).dateComponents([.day], from: adoption.startOfDay(in: utc), to: today.startOfDay(in: utc)).day ?? 0
        return days + 1
    }

    /// 오늘 기록 중 매일 돌봄 종류만, 식사·산책·물·배변 순서로. 0개는 뺀다.
    public static func todayCounts(_ kinds: [EntryKind]) -> [(kind: EntryKind, count: Int)] {
        [EntryKind.meal, .walk, .water, .potty].compactMap { kind in
            let count = kinds.filter { $0 == kind }.count
            return count > 0 ? (kind, count) : nil
        }
    }
}
