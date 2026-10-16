import Foundation
import KkoriDomain

/// "3살 2개월", 추정이면 "약 3살" (FR-PET 엣지 케이스).
enum PetAge {
    static func text(birth: LocalDate, estimated: Bool, now: Date = Date()) -> String {
        let start = birth.startOfDay(in: .current)
        let parts = Calendar.current.dateComponents([.year, .month], from: start, to: now)
        let years = max(parts.year ?? 0, 0)
        let months = max(parts.month ?? 0, 0)
        if estimated {
            return years > 0 ? String(localized: "약 \(years)살") : String(localized: "약 \(months)개월")
        }
        if years == 0 { return String(localized: "\(months)개월") }
        return months == 0 ? String(localized: "\(years)살") : String(localized: "\(years)살 \(months)개월")
    }
}
