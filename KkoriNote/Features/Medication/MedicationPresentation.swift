import Foundation
import KkoriDomain
import KkoriPersistence

extension MedicationType {
    var title: String {
        switch self {
        case .medicine: String(localized: "약")
        case .supplement: String(localized: "영양제")
        case .topical: String(localized: "외용제")
        case .eyeDrop: String(localized: "점안·점이")
        case .other: String(localized: "기타")
        }
    }
}

extension MedicationRoute {
    var title: String {
        switch self {
        case .oral: String(localized: "먹이기")
        case .topical: String(localized: "바르기")
        case .injection: String(localized: "주사")
        case .eye: String(localized: "눈에 넣기")
        case .ear: String(localized: "귀에 넣기")
        case .other: String(localized: "기타")
        }
    }
}

extension CDMedication {
    var type: MedicationType { MedicationType(rawValue: typeRaw ?? "") ?? .medicine }
    var route: MedicationRoute { MedicationRoute(rawValue: routeRaw ?? "") ?? .oral }

    var doseDescription: String {
        "\(doseAmount.formatted()) \(doseUnit ?? "")"
    }

    /// 종료일이 지났으면 종료된 약으로 보관한다 (FR-MED-09).
    func isEnded(asOf now: Date = Date()) -> Bool {
        guard let end = endDate.flatMap(LocalDate.init(isoString:)) else { return false }
        return end < LocalDate(now, in: pet?.homeTimeZone ?? .current)
    }

    /// 현재 유효한 일정(종료되지 않은 것).
    func currentSchedule(asOf now: Date = Date()) -> CDDoseSchedule? {
        let today = LocalDate(now, in: pet?.homeTimeZone ?? .current)
        return activeSchedules.last { schedule in
            guard let end = schedule.endDate.flatMap(LocalDate.init(isoString:)) else { return true }
            return end >= today
        } ?? activeSchedules.last
    }
}

extension RecurrenceRule {
    var summary: String {
        switch self {
        case .daily(let times):
            return String(localized: "매일 \(times.sorted().map(\.display).joined(separator: ", "))")
        case .weekly(let weekdays, let times):
            let symbols = Calendar.current.shortWeekdaySymbols
            let days = weekdays.sorted().compactMap { symbols.indices.contains($0 - 1) ? symbols[$0 - 1] : nil }.joined(separator: "·")
            return String(localized: "매주 \(days) \(times.sorted().map(\.display).joined(separator: ", "))")
        case .everyNDays(let n, let times):
            return String(localized: "\(n)일마다 \(times.sorted().map(\.display).joined(separator: ", "))")
        case .everyNHours(let n, let start):
            return String(localized: "\(start.display)부터 \(n)시간마다")
        case .asNeeded:
            return String(localized: "필요할 때")
        }
    }
}

extension LocalTime {
    var display: String {
        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let date = Calendar.current.date(from: components) ?? Date()
        return date.formatted(date: .omitted, time: .shortened)
    }

    init(date: Date) {
        let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
        self.init(hour: parts.hour ?? 0, minute: parts.minute ?? 0)
    }

    var asDate: Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: Date()) ?? Date()
    }
}
