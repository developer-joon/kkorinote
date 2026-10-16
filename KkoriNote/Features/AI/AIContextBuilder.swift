import CoreData
import Foundation
import KkoriDomain
import KkoriPersistence

/// AI로 보낼 내용을 만든다 (FR-AI-05). 이름·작성자·식별번호·첨부는 보내지 않고, 메모는 사용자가 고른 경우에만 가명화해서 보낸다.
struct AIContextBuilder {
    let pet: CDPet
    let interval: DateInterval
    let data: ReportData
    let weightUnit: WeightUnit
    let includeNotes: Bool
    let caregiverNames: [String]

    var pseudonymizer: Pseudonymizer {
        Pseudonymizer(petNames: [pet.displayName], peopleNames: caregiverNames)
    }

    func context(includeGaps: Bool = false) -> AIService.Context {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        var lines = data.entries.prefix(400).map { entry -> String in
            var line = "\(formatter.string(from: entry.occurredAt ?? Date())) \(entry.kind?.title ?? "") · \(entry.decodedPayload?.summary(weightUnit: weightUnit) ?? "")"
            if includeNotes, let note = entry.note {
                line += " · \(String(localized: "메모")): \(note)"
            }
            return String(pseudonymizer.redact(line).prefix(300))
        }
        for stat in data.doseStats where lines.count < 400 {
            lines.append(String(pseudonymizer.redact(String(localized: "투약 요약 · \(stat.name) \(stat.dose) · 예정 \(stat.total) 완료 \(stat.done) 건너뜀 \(stat.skipped) 기록 없음 \(stat.missed)")).prefix(300)))
        }
        var total = 0
        lines = lines.filter { line in
            total += line.count
            return total <= 39_000
        }
        let latestWeight = data.weights.filter { !$0.excluded }.max { $0.date < $1.date }
        return AIService.Context(
            species: pet.speciesOther.map { pseudonymizer.redact($0) } ?? pet.species.title,
            ageText: pet.birthLocalDate.map { PetAge.text(birth: $0, estimated: pet.birthDateEstimated) },
            weightText: latestWeight.map { weightUnit.format(WeightUnit.kg.convert($0.kilograms, to: weightUnit)) },
            periodStart: LocalDate(interval.start, in: .current).isoString,
            periodEnd: LocalDate(interval.end.addingTimeInterval(-1), in: .current).isoString,
            records: lines,
            gaps: includeGaps ? MissingInfo.gaps(for: pet, data: data) : nil)
    }
}

/// 누락 정보 규칙 (FR-AI-03). 규칙 결과를 먼저 보여주고 AI는 설명을 보탠다.
enum MissingInfo {
    static func gaps(for pet: CDPet, data: ReportData, now: Date = Date()) -> [String] {
        var gaps: [String] = []
        if pet.birthLocalDate == nil { gaps.append(String(localized: "생일 또는 추정 나이가 없어요")) }
        if pet.neuter == .unknown { gaps.append(String(localized: "중성화 여부가 비어 있어요")) }
        let entries = Array((pet.entries ?? []).filter { $0.deletedAt == nil })
        let weights = entries.filter { $0.kind == .weight }.compactMap(\.occurredAt)
        if weights.isEmpty {
            gaps.append(String(localized: "체중 기록이 없어요"))
        } else if let last = weights.max(), now.timeIntervalSince(last) > 90 * 86_400 {
            gaps.append(String(localized: "마지막 체중 기록이 3개월보다 오래됐어요"))
        }
        let vaccinations = entries.filter { $0.kind == .vaccination }
        if vaccinations.isEmpty {
            gaps.append(String(localized: "예방접종 기록이 없어요"))
        } else if VaccinationSchedule.upcoming(vaccinations, limit: 1).isEmpty {
            gaps.append(String(localized: "다음 예방접종 예정일이 입력되지 않았어요"))
        }
        if (pet.providers ?? []).filter({ $0.deletedAt == nil }).isEmpty { gaps.append(String(localized: "다니는 동물병원 정보가 없어요")) }
        if pet.allergyList.isEmpty { gaps.append(String(localized: "알레르기 여부가 기록되지 않았어요 (없으면 '없음'으로 적어 두면 좋아요)")) }
        for medication in (pet.medications ?? []) where medication.deletedAt == nil && !medication.isEnded() && medication.currentSchedule() == nil {
            gaps.append(String(localized: "\(medication.name ?? "") 약의 복용 일정이 없어요"))
        }
        return gaps
    }
}
