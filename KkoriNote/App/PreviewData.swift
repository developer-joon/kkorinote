import CoreData
#if DEBUG
import Foundation
import KkoriDomain
import KkoriPersistence

/// SwiftUI 미리보기 전용 샘플 데이터. 릴리스 빌드에 포함되지 않는다.
enum PreviewData {
    static func populate(_ env: AppEnvironment) {
        let seoul = TimeZone(identifier: "Asia/Seoul")!
        guard let kong = try? env.pets.create(name: "콩이", species: .dog, homeTimeZone: seoul),
              let dubu = try? env.pets.create(name: "두부", species: .cat, homeTimeZone: seoul),
              let kongID = kong.id, let dubuID = dubu.id else { return }
        kong.breed = "말티즈"
        kong.birthLocalDate = LocalDate(year: 2021, month: 4, day: 2)
        kong.allergyList = ["닭고기"]
        try? env.pets.saveEdits(kong)
        let now = Date()
        let samples: [(UUID, EntryPayload, TimeInterval, String?)] = [
            (kongID, .walk(.init(durationMinutes: 40)), -3600, "공원 한 바퀴"),
            (kongID, .meal(.init(food: .dry, amount: 60, amountUnit: "g", eaten: .all)), -7200, nil),
            (dubuID, .potty(.init(type: .poop, condition: .normal)), -10800, nil),
            (kongID, .weight(.init(value: 3.42, unit: .kg)), -86400, nil),
            (dubuID, .symptom(.init(signs: [.vomiting], severity: 1)), -90000, "아침에 한 번"),
            (kongID, .vaccination(.init(name: "종합백신(DHPPL)", nextDue: LocalDate(year: 2027, month: 4, day: 1))), -86400 * 20, nil),
        ]
        for (petID, payload, offset, note) in samples {
            _ = try? env.entries.create(EntryDraft(petID: petID, payload: payload, occurredAt: now.addingTimeInterval(offset), note: note), author: "엄마")
        }
    }
}
#endif
