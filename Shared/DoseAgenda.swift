import CoreData
import Foundation
import KkoriDomain
import KkoriPersistence

/// 저장소의 약·일정·투약 기록을 모아 기간 안의 투약 목록을 만든다.
struct DoseAgenda {
    struct Entry: Identifiable {
        let item: DoseItem
        let medication: CDMedication
        let event: CDDoseEvent?
        var id: UUID { item.eventID }
        var pet: CDPet? { medication.pet }
    }

    let context: NSManagedObjectContext

    /// 추모 모드·삭제된 반려동물과 삭제·종료된 약은 제외한다.
    func activeMedications(petIDs: [UUID]?) throws -> [CDMedication] {
        try context.fetch(MedicationRepository.medicationsRequest(petIDs: petIDs))
            .filter { $0.pet?.status == .active }
    }

    func entries(petIDs: [UUID]?, in interval: DateInterval, now: Date = Date()) throws -> [Entry] {
        let medications = try activeMedications(petIDs: petIDs)
        guard !medications.isEmpty else { return [] }
        let events = try context.fetch(DoseRepository.eventsRequest(medicationIDs: medications.compactMap(\.id), range: interval))
        var eventsByID: [UUID: CDDoseEvent] = [:]
        for event in events { if let id = event.id { eventsByID[id] = event } }
        let recorded = eventsByID.compactMapValues(\.status)

        var result: [Entry] = []
        for medication in medications {
            for schedule in medication.activeSchedules {
                guard let spec = schedule.spec else { continue }
                for item in DosePlanner.items(for: spec, in: interval, recorded: recorded, now: now) {
                    result.append(Entry(item: item, medication: medication, event: eventsByID[item.eventID]))
                }
            }
        }
        return result.sorted { $0.item.scheduledAt < $1.item.scheduledAt }
    }

    /// 기기 기준 오늘 하루.
    static func today(now: Date = Date()) -> DateInterval {
        let start = Calendar.current.startOfDay(for: now)
        return DateInterval(start: start, end: Calendar.current.date(byAdding: .day, value: 1, to: start)!)
    }
}
