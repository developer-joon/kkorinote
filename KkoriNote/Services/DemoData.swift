import CoreData
import Foundation
import KkoriDomain
import KkoriPersistence

/// 심사·시연용 데모 데이터 (APP_STORE §8). 설정 > 버전을 5번 누르면 나타나는 메뉴에서만 불러온다.
/// 반려동물 2마리, 최근 90일 기록, 약 일정, 접종, 병원 예약을 만든다. 실제 사용자 데이터와 섞이지 않게 이름 앞에 "데모"를 붙인다.
enum DemoData {
    static func load(into env: AppEnvironment, now: Date = Date()) throws {
        let tz = TimeZone.current
        let kong = try env.pets.create(name: String(localized: "데모 콩이"), species: .dog, homeTimeZone: tz)
        kong.breed = String(localized: "말티즈")
        kong.sex = .female
        kong.neuter = .yes
        kong.birthLocalDate = LocalDate(Calendar.current.date(byAdding: .year, value: -4, to: now)!, in: tz)
        kong.allergyList = [String(localized: "닭고기")]
        try env.pets.saveEdits(kong)
        let dubu = try env.pets.create(name: String(localized: "데모 두부"), species: .cat, homeTimeZone: tz)
        dubu.birthLocalDate = LocalDate(Calendar.current.date(byAdding: .year, value: -7, to: now)!, in: tz)
        dubu.conditionList = [String(localized: "신장 수치 관찰 중")]
        try env.pets.saveEdits(dubu)
        guard let kongID = kong.id, let dubuID = dubu.id else { return }

        let calendar = Calendar.current
        let start = calendar.startOfDay(for: now)
        for dayOffset in 0..<90 {
            let day = calendar.date(byAdding: .day, value: -dayOffset, to: start)!
            func at(_ hour: Int, _ minute: Int = 0) -> Date { calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day)! }
            var records: [(UUID, EntryPayload, Date)] = [
                (kongID, .meal(.init(food: .dry, amount: 60, amountUnit: "g", eaten: dayOffset % 9 == 0 ? .half : .all)), at(8)),
                (kongID, .walk(.init(activity: .walk, durationMinutes: 30 + (dayOffset % 3) * 10)), at(19)),
                (kongID, .potty(.init(type: .poop, condition: dayOffset == 12 ? .soft : .normal)), at(19, 20)),
                (dubuID, .meal(.init(food: .wet, amount: 1, amountUnit: String(localized: "개"), eaten: .most)), at(7, 30)),
            ]
            if dayOffset % 7 == 0 {
                records.append((kongID, .weight(.init(value: 3.4 + Double(dayOffset % 21) / 100, unit: .kg)), at(9)))
                records.append((dubuID, .weight(.init(value: 4.8 - Double(dayOffset) / 900, unit: .kg)), at(9, 10)))
            }
            if dayOffset == 15 { records.append((dubuID, .symptom(.init(signs: [.vomiting], severity: 1)), at(14))) }
            for (petID, payload, date) in records where date <= now {
                try env.entries.create(EntryDraft(petID: petID, payload: payload, occurredAt: date), author: env.settings.authorName)
            }
        }
        try env.entries.create(EntryDraft(
            petID: kongID,
            payload: .vaccination(.init(name: String(localized: "종합백신(DHPPL)"), nextDue: LocalDate(calendar.date(byAdding: .day, value: 20, to: now)!, in: tz))),
            occurredAt: calendar.date(byAdding: .year, value: -1, to: now)!.addingTimeInterval(20 * 86_400)), author: nil)
        try env.entries.create(EntryDraft(
            petID: dubuID, payload: .vetVisit(.init(type: .checkup, diagnosis: String(localized: "신장 수치 약간 높음, 3개월 후 재검"), cost: 85000)),
            occurredAt: calendar.date(byAdding: .day, value: -40, to: now)!), author: nil)

        // 기타 측정 그래프(FR-WGT-07)가 보이도록 신장 수치 3회.
        for (daysAgo, value) in [(80, 34.0), (50, 31.0), (20, 29.0)] {
            try env.entries.create(EntryDraft(
                petID: dubuID, payload: .measurement(.init(name: "BUN", value: value, unit: "mg/dL")),
                occurredAt: calendar.date(byAdding: .day, value: -daysAgo, to: now)!), author: nil)
        }

        let medication = try env.medications.create(petID: dubuID, name: String(localized: "신장 보조제"), type: .supplement, doseAmount: 1,
                                                    doseUnit: String(localized: "포"), route: .oral,
                                                    startDate: LocalDate(calendar.date(byAdding: .day, value: -30, to: now)!, in: tz))
        try env.medications.addSchedule(to: medication, rule: .daily(times: [LocalTime(hour: 8, minute: 0), LocalTime(hour: 20, minute: 0)]),
                                        startDate: LocalDate(calendar.date(byAdding: .day, value: -30, to: now)!, in: tz), endDate: nil)
        try env.appointments.create(petID: dubuID, type: .checkup, title: String(localized: "신장 재검"), at: calendar.date(byAdding: .day, value: 10, to: now)!,
                                    providerID: try env.providers.create(petID: dubuID, name: String(localized: "데모 동물병원"), phone: "02-000-0000").id,
                                    repeatMonths: 3)
        env.settings.selectedPetID = nil
    }
}
