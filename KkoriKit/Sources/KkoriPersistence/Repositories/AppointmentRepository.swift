import CoreData
import Foundation
import KkoriDomain

public enum AppointmentStatus: String, Codable, Sendable { case scheduled, completed, cancelled }

extension CDAppointment {
    public var status: AppointmentStatus {
        get { AppointmentStatus(rawValue: statusRaw ?? "") ?? .scheduled }
        set { statusRaw = newValue.rawValue }
    }
    public var type: EntryPayload.VisitType {
        get { EntryPayload.VisitType(rawValue: typeRaw ?? "") ?? .checkup }
        set { typeRaw = newValue.rawValue }
    }
}

/// 병원 예약·검진·미용 일정 (FR-VET-02/03).
public struct AppointmentRepository {
    let context: NSManagedObjectContext
    let permissions: WritePermissionChecking
    let now: () -> Date

    public init(context: NSManagedObjectContext, permissions: WritePermissionChecking = AllowAllPermissions(), now: @escaping () -> Date = Date.init) {
        self.context = context
        self.permissions = permissions
        self.now = now
    }

    public static func scheduledRequest(petIDs: [UUID]?) -> NSFetchRequest<CDAppointment> {
        var predicates = [NSPredicate(format: "deletedAt == nil AND pet.deletedAt == nil AND statusRaw == %@", AppointmentStatus.scheduled.rawValue)]
        if let petIDs { predicates.append(NSPredicate(format: "pet.id IN %@", petIDs)) }
        let request = CDAppointment.fetchRequest()
        request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        request.sortDescriptors = [NSSortDescriptor(key: "scheduledAt", ascending: true)]
        return request
    }

    @discardableResult
    public func create(petID: UUID, type: EntryPayload.VisitType, title: String?, at date: Date, providerID: UUID?,
                       repeatMonths: Int, reminderOffsets: [Int] = [60, 1440], note: String? = nil) throws -> CDAppointment {
        guard let pet = try PetRepository(context: context).pet(id: petID) else { throw PersistenceError.notFound }
        guard permissions.canWrite(pet) else { throw PersistenceError.readOnly }
        let appointment = context.insert(CDAppointment.self, alongside: pet)
        appointment.id = UUID()
        appointment.pet = pet
        appointment.type = type
        appointment.title = title
        appointment.scheduledAt = date
        appointment.repeatMonths = Int64(max(repeatMonths, 0))
        appointment.reminderOffsetMinutes = reminderOffsets
        appointment.note = note
        appointment.status = .scheduled
        appointment.provider = try providerID.flatMap { try ProviderRepository(context: context).provider(id: $0) }
        appointment.createdAt = now()
        appointment.updatedAt = now()
        try context.save()
        return appointment
    }

    public func saveEdits(_ appointment: CDAppointment) throws {
        guard permissions.canWrite(appointment) else {
            context.rollback()
            throw PersistenceError.readOnly
        }
        appointment.updatedAt = now()
        try context.saveIfNeeded()
    }

    public struct Completion {
        public let visit: CDEntry
        public let next: CDAppointment?
    }

    /// 방문 완료: 방문 기록을 만들고, 반복 일정이면 다음 예약을 만든다.
    public func complete(_ appointment: CDAppointment, visit: EntryPayload.VetVisit, note: String?, author: String?, at date: Date? = nil) throws -> Completion {
        guard permissions.canWrite(appointment), let pet = appointment.pet, let petID = pet.id else { throw PersistenceError.readOnly }
        var payload = visit
        payload.appointmentID = appointment.id
        payload.providerID = appointment.provider?.id
        let entry = try EntryRepository(context: context, permissions: permissions, now: now).create(
            EntryDraft(petID: petID, payload: .vetVisit(payload), occurredAt: date ?? appointment.scheduledAt ?? now(), note: note),
            author: author)
        appointment.status = .completed
        appointment.visitEntryID = entry.id
        appointment.updatedAt = now()

        var next: CDAppointment?
        if appointment.repeatMonths > 0, let scheduledAt = appointment.scheduledAt,
           let nextDate = Calendar.current.date(byAdding: .month, value: Int(appointment.repeatMonths), to: scheduledAt) {
            next = try create(petID: petID, type: appointment.type, title: appointment.title, at: nextDate,
                              providerID: appointment.provider?.id, repeatMonths: Int(appointment.repeatMonths),
                              reminderOffsets: appointment.reminderOffsetMinutes, note: nil)
        }
        try context.save()
        return Completion(visit: entry, next: next)
    }

    public func cancel(_ appointment: CDAppointment) throws {
        guard permissions.canWrite(appointment) else { throw PersistenceError.readOnly }
        appointment.status = .cancelled
        appointment.updatedAt = now()
        try context.save()
    }

    public func softDelete(_ appointment: CDAppointment) throws {
        guard permissions.canWrite(appointment) else { throw PersistenceError.readOnly }
        appointment.deletedAt = now()
        try context.save()
    }
}

/// 병원 정보 (FR-VET-05). 공유 단위를 지키기 위해 반려동물마다 따로 둔다.
public struct ProviderRepository {
    let context: NSManagedObjectContext
    let permissions: WritePermissionChecking

    public init(context: NSManagedObjectContext, permissions: WritePermissionChecking = AllowAllPermissions()) {
        self.context = context
        self.permissions = permissions
    }

    public static func providersRequest(petIDs: [UUID]?) -> NSFetchRequest<CDProvider> {
        var predicates = [NSPredicate(format: "deletedAt == nil AND pet.deletedAt == nil")]
        if let petIDs { predicates.append(NSPredicate(format: "pet.id IN %@", petIDs)) }
        let request = CDProvider.fetchRequest()
        request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        request.sortDescriptors = [NSSortDescriptor(key: "name", ascending: true)]
        return request
    }

    public func provider(id: UUID) throws -> CDProvider? {
        let request = CDProvider.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    @discardableResult
    public func create(petID: UUID, name: String, phone: String? = nil, address: String? = nil, veterinarian: String? = nil, note: String? = nil) throws -> CDProvider {
        guard let pet = try PetRepository(context: context).pet(id: petID) else { throw PersistenceError.notFound }
        guard permissions.canWrite(pet) else { throw PersistenceError.readOnly }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw PersistenceError.invalidInput("name") }
        let provider = context.insert(CDProvider.self, alongside: pet)
        provider.id = UUID()
        provider.pet = pet
        provider.name = trimmed
        provider.phone = phone
        provider.address = address
        provider.veterinarian = veterinarian
        provider.note = note
        provider.createdAt = Date()
        provider.updatedAt = Date()
        try context.save()
        return provider
    }

    public func saveEdits(_ provider: CDProvider) throws {
        guard permissions.canWrite(provider) else {
            context.rollback()
            throw PersistenceError.readOnly
        }
        provider.updatedAt = Date()
        try context.saveIfNeeded()
    }

    public func softDelete(_ provider: CDProvider) throws {
        guard permissions.canWrite(provider) else { throw PersistenceError.readOnly }
        provider.deletedAt = Date()
        try context.save()
    }
}

public enum ReminderRepeat: String, Codable, CaseIterable, Sendable { case none, daily, weekly, monthly }

extension CDReminder {
    public var repeatRule: ReminderRepeat {
        get { ReminderRepeat(rawValue: repeatRaw ?? "") ?? .none }
        set { repeatRaw = newValue.rawValue }
    }
}

/// 자유 일정 (FR-NTF-01).
public struct ReminderRepository {
    let context: NSManagedObjectContext
    let permissions: WritePermissionChecking

    public init(context: NSManagedObjectContext, permissions: WritePermissionChecking = AllowAllPermissions()) {
        self.context = context
        self.permissions = permissions
    }

    public static func openRequest(petIDs: [UUID]?) -> NSFetchRequest<CDReminder> {
        var predicates = [NSPredicate(format: "deletedAt == nil AND pet.deletedAt == nil AND isDone == NO")]
        if let petIDs { predicates.append(NSPredicate(format: "pet.id IN %@", petIDs)) }
        let request = CDReminder.fetchRequest()
        request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        request.sortDescriptors = [NSSortDescriptor(key: "fireAt", ascending: true)]
        return request
    }

    @discardableResult
    public func create(petID: UUID, title: String, at date: Date, repeat rule: ReminderRepeat, reminderOffsets: [Int] = [0], note: String? = nil) throws -> CDReminder {
        guard let pet = try PetRepository(context: context).pet(id: petID) else { throw PersistenceError.notFound }
        guard permissions.canWrite(pet) else { throw PersistenceError.readOnly }
        let reminder = context.insert(CDReminder.self, alongside: pet)
        reminder.id = UUID()
        reminder.pet = pet
        reminder.title = title
        reminder.fireAt = date
        reminder.repeatRule = rule
        reminder.reminderOffsets = try? JSONEncoder().encode(reminderOffsets)
        reminder.note = note
        reminder.createdAt = Date()
        reminder.updatedAt = Date()
        try context.save()
        return reminder
    }

    /// 완료 처리. 반복 일정이면 다음 날짜로 넘긴다.
    public func complete(_ reminder: CDReminder) throws {
        guard permissions.canWrite(reminder) else { throw PersistenceError.readOnly }
        let calendar = Calendar.current
        switch reminder.repeatRule {
        case .none: reminder.isDone = true
        case .daily: reminder.fireAt = reminder.fireAt.flatMap { calendar.date(byAdding: .day, value: 1, to: $0) }
        case .weekly: reminder.fireAt = reminder.fireAt.flatMap { calendar.date(byAdding: .day, value: 7, to: $0) }
        case .monthly: reminder.fireAt = reminder.fireAt.flatMap { calendar.date(byAdding: .month, value: 1, to: $0) }
        }
        reminder.updatedAt = Date()
        try context.save()
    }

    public func softDelete(_ reminder: CDReminder) throws {
        guard permissions.canWrite(reminder) else { throw PersistenceError.readOnly }
        reminder.deletedAt = Date()
        try context.save()
    }
}

extension CDReminder {
    public var reminderOffsetMinutes: [Int] {
        reminderOffsets.flatMap { try? JSONDecoder().decode([Int].self, from: $0) } ?? [0]
    }
}

public enum DocumentType: String, Codable, CaseIterable, Sendable { case photo, labResult, prescription, vaccineCertificate, receipt, other }

extension CDAttachment {
    public var documentType: DocumentType {
        get { DocumentType(rawValue: documentTypeRaw ?? "") ?? .photo }
        set { documentTypeRaw = newValue.rawValue }
    }
}

/// 사진·문서 첨부 (FR-ATT). 무료 한도 검사는 호출자가 FreeTierPolicy로 한다.
public struct AttachmentRepository {
    let context: NSManagedObjectContext
    let permissions: WritePermissionChecking

    public init(context: NSManagedObjectContext, permissions: WritePermissionChecking = AllowAllPermissions()) {
        self.context = context
        self.permissions = permissions
    }

    /// 삭제되지 않은 내 첨부 수(무료 한도 계산용).
    public func liveCount() throws -> Int {
        let request = CDAttachment.fetchRequest()
        request.predicate = NSPredicate(format: "deletedAt == nil AND entry.deletedAt == nil")
        return try context.count(for: request)
    }

    @discardableResult
    public func add(to entry: CDEntry, data: Data, thumbnail: Data?, contentType: String, documentType: DocumentType,
                    title: String?, documentDate: LocalDate? = nil) throws -> CDAttachment {
        guard permissions.canWrite(entry) else { throw PersistenceError.readOnly }
        let attachment = context.insert(CDAttachment.self, alongside: entry)
        attachment.id = UUID()
        attachment.entry = entry
        attachment.data = data
        attachment.thumbnail = thumbnail
        attachment.contentType = contentType
        attachment.documentType = documentType
        attachment.title = title
        attachment.documentDate = documentDate?.isoString
        attachment.createdAt = Date()
        attachment.updatedAt = Date()
        try context.save()
        return attachment
    }

    public func softDelete(_ attachment: CDAttachment) throws {
        guard permissions.canWrite(attachment) else { throw PersistenceError.readOnly }
        attachment.deletedAt = Date()
        try context.save()
    }
}
