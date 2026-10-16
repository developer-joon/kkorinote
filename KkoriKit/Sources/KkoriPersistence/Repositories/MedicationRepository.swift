import CoreData
import Foundation
import KkoriDomain

public enum MedicationType: String, Codable, CaseIterable, Sendable { case medicine, supplement, topical, eyeDrop, other }
public enum MedicationRoute: String, Codable, CaseIterable, Sendable { case oral, topical, injection, eye, ear, other }

public struct MedicationRepository {
    let context: NSManagedObjectContext
    let permissions: WritePermissionChecking
    let now: () -> Date

    public init(context: NSManagedObjectContext, permissions: WritePermissionChecking = AllowAllPermissions(), now: @escaping () -> Date = Date.init) {
        self.context = context
        self.permissions = permissions
        self.now = now
    }

    public static func medicationsRequest(petIDs: [UUID]?) -> NSFetchRequest<CDMedication> {
        var predicates = [NSPredicate(format: "deletedAt == nil AND pet.deletedAt == nil")]
        if let petIDs { predicates.append(NSPredicate(format: "pet.id IN %@", petIDs)) }
        let request = CDMedication.fetchRequest()
        request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        request.sortDescriptors = [NSSortDescriptor(key: "name", ascending: true)]
        return request
    }

    @discardableResult
    public func create(
        petID: UUID, name: String, type: MedicationType = .medicine, doseAmount: Double, doseUnit: String,
        route: MedicationRoute = .oral, startDate: LocalDate? = nil, endDate: LocalDate? = nil, note: String? = nil
    ) throws -> CDMedication {
        guard let pet = try PetRepository(context: context).pet(id: petID) else { throw PersistenceError.notFound }
        guard permissions.canWrite(pet) else { throw PersistenceError.readOnly }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw PersistenceError.invalidInput("name") }
        if let startDate, let endDate, endDate < startDate { throw PersistenceError.invalidInput("endDate") }

        let medication = context.insert(CDMedication.self, alongside: pet)
        let date = now()
        medication.id = UUID()
        medication.pet = pet
        medication.name = trimmed
        medication.typeRaw = type.rawValue
        medication.doseAmount = doseAmount
        medication.doseUnit = doseUnit
        medication.routeRaw = route.rawValue
        medication.startDate = (startDate ?? LocalDate(date, in: pet.homeTimeZone)).isoString
        medication.endDate = endDate?.isoString
        medication.note = note
        medication.createdAt = date
        medication.updatedAt = date
        try context.save()
        return medication
    }

    public func saveEdits(_ medication: CDMedication) throws {
        guard permissions.canWrite(medication) else {
            context.rollback()
            throw PersistenceError.readOnly
        }
        if let start = medication.startDate.flatMap(LocalDate.init(isoString:)),
           let end = medication.endDate.flatMap(LocalDate.init(isoString:)), end < start {
            throw PersistenceError.invalidInput("endDate")
        }
        medication.updatedAt = now()
        try context.saveIfNeeded()
    }

    @discardableResult
    public func addSchedule(
        to medication: CDMedication, rule: RecurrenceRule, startDate: LocalDate, endDate: LocalDate?, reminderOffsets: [Int] = [0]
    ) throws -> CDDoseSchedule {
        guard permissions.canWrite(medication) else { throw PersistenceError.readOnly }
        if let endDate, endDate < startDate { throw PersistenceError.invalidInput("endDate") }
        let schedule = context.insert(CDDoseSchedule.self, alongside: medication)
        let date = now()
        schedule.id = UUID()
        schedule.medication = medication
        schedule.rule = try JSONEncoder().encode(rule)
        schedule.startDate = startDate.isoString
        schedule.endDate = endDate?.isoString
        schedule.reminderOffsetMinutes = reminderOffsets
        schedule.createdAt = date
        schedule.updatedAt = date
        try context.save()
        return schedule
    }

    /// 일정 변경: 기존 일정은 전날로 끝내고 새 일정을 만든다. 과거 투약 기록은 그대로 남는다 (FR-MED-11).
    @discardableResult
    public func replaceSchedule(
        _ schedule: CDDoseSchedule, rule: RecurrenceRule, effectiveFrom: LocalDate, endDate: LocalDate? = nil, reminderOffsets: [Int]? = nil
    ) throws -> CDDoseSchedule {
        guard let medication = schedule.medication else { throw PersistenceError.notFound }
        guard permissions.canWrite(schedule) else { throw PersistenceError.readOnly }
        let offsets = reminderOffsets ?? schedule.reminderOffsetMinutes
        if let start = schedule.startDate.flatMap(LocalDate.init(isoString:)), start >= effectiveFrom {
            // 아직 시작하지 않은 일정은 이력이 없으므로 지운다.
            schedule.deletedAt = now()
        } else {
            schedule.endDate = effectiveFrom.adding(days: -1).isoString
            schedule.updatedAt = now()
        }
        return try addSchedule(to: medication, rule: rule, startDate: effectiveFrom, endDate: endDate, reminderOffsets: offsets)
    }

    public func softDelete(_ medication: CDMedication) throws {
        guard permissions.canWrite(medication) else { throw PersistenceError.readOnly }
        medication.deletedAt = now()
        try context.save()
    }
}
