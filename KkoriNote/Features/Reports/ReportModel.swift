import CoreData
import Foundation
import KkoriDomain
import KkoriPersistence

/// 리포트에 넣을 항목과 민감정보 제외 옵션 (FR-RPT-03/05).
struct ReportOptions: Equatable {
    enum Section: String, CaseIterable, Identifiable {
        case healthNotes, medications, doseHistory, vaccinations, weight, symptoms, visits
        var id: Self { self }
        var title: String {
            switch self {
            case .healthNotes: String(localized: "알레르기·지병·주의사항")
            case .medications: String(localized: "현재 복용 중인 약")
            case .doseHistory: String(localized: "투약 기록")
            case .vaccinations: String(localized: "예방접종")
            case .weight: String(localized: "체중")
            case .symptoms: String(localized: "증상·관찰")
            case .visits: String(localized: "병원 방문")
            }
        }
    }

    var interval: DateInterval
    var sections: Set<Section> = Set(Section.allCases)
    var includeWeightChart = true
    /// 동물등록번호·마이크로칩·보험 (기본 제외).
    var includeIdentifiers = false
    var includeAuthorNames = false
    var includeNotes = true
    /// AI가 만든 병원 질문 목록 (M8). 리포트에 "AI 생성"으로 표시된다.
    var aiQuestions: String?

    static func freeDefault(now: Date = Date()) -> ReportOptions {
        let end = Calendar.current.startOfDay(for: now).addingTimeInterval(86_400)
        return ReportOptions(interval: DateInterval(start: end.addingTimeInterval(-Double(FreeTierPolicy.freeReportDays) * 86_400), end: end),
                             includeWeightChart: false)
    }
}

/// 리포트·요약에 쓰는 집계 (FR-RPT-02).
struct ReportData {
    struct DoseStat: Identifiable {
        let id: NSManagedObjectID
        let name: String
        let dose: String
        let schedule: String
        let done: Int
        let skipped: Int
        let missed: Int
        var total: Int { done + skipped + missed }
    }

    let pet: CDPet
    let interval: DateInterval
    let entries: [CDEntry]
    let medications: [CDMedication]
    let doseStats: [DoseStat]
    let weights: [WeightTrend.Point]

    var countsByKind: [(EntryKind, Int)] {
        let counts = Dictionary(grouping: entries.compactMap(\.kind), by: { $0 }).mapValues(\.count)
        return EntryKind.allCases.compactMap { kind in counts[kind].map { (kind, $0) } }
    }

    var symptoms: [CDEntry] { entries.filter { $0.kind == .symptom } }
    var visits: [CDEntry] { entries.filter { $0.kind == .vetVisit } }
    var weightEntries: [CDEntry] { entries.filter { $0.kind == .weight } }
    var vaccinations: [CDEntry] { entries.filter { $0.kind == .vaccination } }

    /// 기간 중 병원비 합계(통화별). 통화가 섞여 있으면 각각 보여준다.
    var vetCostTotals: [(currency: String, amount: Decimal)] {
        var totals: [String: Decimal] = [:]
        for entry in visits {
            if case .vetVisit(let visit) = entry.decodedPayload, let cost = visit.cost {
                totals[visit.currencyCode, default: 0] += cost
            }
        }
        return totals.sorted { $0.key < $1.key }.map { ($0.key, $0.value) }
    }

    var doseCompletionRate: Int? {
        let total = doseStats.reduce(0) { $0 + $1.total }
        guard total > 0 else { return nil }
        return doseStats.reduce(0) { $0 + $1.done } * 100 / total
    }

    static func load(pet: CDPet, interval: DateInterval, context: NSManagedObjectContext, now: Date = Date()) throws -> ReportData {
        guard let petID = pet.id else { throw PersistenceError.notFound }
        let entries = try context.fetch(EntryRepository.timelineRequest(petIDs: [petID], range: interval))
            .sorted { ($0.occurredAt ?? .distantPast) < ($1.occurredAt ?? .distantPast) }
        let medications = try context.fetch(MedicationRepository.medicationsRequest(petIDs: [petID]))
        let pastInterval = DateInterval(start: interval.start, end: min(interval.end, now))
        let agenda = interval.start < now ? try DoseAgenda(context: context).entries(petIDs: [petID], in: pastInterval, now: now) : []
        let stats = medications.compactMap { medication -> DoseStat? in
            let mine = agenda.filter { $0.medication == medication }
            guard !mine.isEmpty else { return nil }
            return DoseStat(
                id: medication.objectID, name: medication.name ?? "", dose: medication.doseDescription,
                schedule: medication.currentSchedule()?.decodedRule?.summary ?? "",
                done: mine.filter { $0.item.state == .done }.count,
                skipped: mine.filter { $0.item.state == .skipped }.count,
                missed: mine.filter { $0.item.state == .late }.count)
        }
        let weights = entries.compactMap { entry -> WeightTrend.Point? in
            guard case .weight(let w) = entry.decodedPayload, let date = entry.occurredAt else { return nil }
            return WeightTrend.Point(date: date, kilograms: w.kilograms(), excluded: w.excludedFromChart)
        }
        return ReportData(pet: pet, interval: interval, entries: entries,
                          medications: medications.filter { !$0.isEnded(asOf: interval.start) },
                          doseStats: stats, weights: weights)
    }
}
