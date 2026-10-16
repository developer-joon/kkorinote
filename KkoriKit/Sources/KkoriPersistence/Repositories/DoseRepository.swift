import CoreData
import Foundation
import KkoriDomain

public struct DoseRepository {
    public struct CompletionResult {
        public let event: CDDoseEvent
        /// 다른 사람이 이미 완료했으면 그 사람 이름 ("이미 △△님이 완료했어요", FR-MED-07).
        public let alreadyCompletedBy: String?
        public let alreadyCompleted: Bool
    }

    let context: NSManagedObjectContext
    let permissions: WritePermissionChecking
    let now: () -> Date

    public init(context: NSManagedObjectContext, permissions: WritePermissionChecking = AllowAllPermissions(), now: @escaping () -> Date = Date.init) {
        self.context = context
        self.permissions = permissions
        self.now = now
    }

    public static func eventsRequest(medicationIDs: [UUID]?, range: DateInterval?) -> NSFetchRequest<CDDoseEvent> {
        var predicates = [NSPredicate(format: "deletedAt == nil AND medication.deletedAt == nil AND medication.pet.deletedAt == nil")]
        if let medicationIDs { predicates.append(NSPredicate(format: "medication.id IN %@", medicationIDs)) }
        if let range {
            predicates.append(NSPredicate(
                format: "(scheduledAt >= %@ AND scheduledAt < %@) OR (scheduledAt == nil AND completedAt >= %@ AND completedAt < %@)",
                range.start as NSDate, range.end as NSDate, range.start as NSDate, range.end as NSDate))
        }
        let request = CDDoseEvent.fetchRequest()
        request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        request.sortDescriptors = [NSSortDescriptor(key: "scheduledAt", ascending: false)]
        return request
    }

    /// 예정 투약 완료. 같은 일정·시각의 이벤트가 이미 완료돼 있으면 먼저 완료한 기록을 유지한다 (FR-MED-05).
    /// `scheduleID`/`scheduledAt`이 nil이면 필요 시 투약(PRN)으로 새 이벤트를 만든다.
    @discardableResult
    public func complete(medication: CDMedication, scheduleID: UUID?, scheduledAt: Date?, at completedAt: Date, by who: String?) throws -> CompletionResult {
        guard permissions.canWrite(medication) else { throw PersistenceError.readOnly }
        let event = try findOrInsert(medication: medication, scheduleID: scheduleID, scheduledAt: scheduledAt)
        if event.status == .done {
            return CompletionResult(event: event, alreadyCompletedBy: event.completedBy, alreadyCompleted: true)
        }
        event.status = .done
        event.completedAt = completedAt
        event.completedBy = who
        event.skipReason = nil
        event.updatedAt = now()
        if medication.tracksStock {
            medication.stockQuantity = max(0, medication.stockQuantity - medication.doseAmount)
        }
        try mirror(event, medication: medication)
        try context.save()
        return CompletionResult(event: event, alreadyCompletedBy: nil, alreadyCompleted: false)
    }

    @discardableResult
    public func skip(medication: CDMedication, scheduleID: UUID, scheduledAt: Date, at date: Date, by who: String?, reason: String?) throws -> CDDoseEvent {
        guard permissions.canWrite(medication) else { throw PersistenceError.readOnly }
        let event = try findOrInsert(medication: medication, scheduleID: scheduleID, scheduledAt: scheduledAt)
        guard event.status != .done else { return event }
        event.status = .skipped
        event.completedAt = date
        event.completedBy = who
        event.skipReason = reason
        event.updatedAt = now()
        try mirror(event, medication: medication)
        try context.save()
        return event
    }

    /// 완료·건너뜀 취소. 예정 이벤트는 기록을 지우고 미완료 상태로 돌아간다. 소모한 재고도 되돌린다.
    public func undo(_ event: CDDoseEvent) throws {
        guard permissions.canWrite(event) else { throw PersistenceError.readOnly }
        if event.status == .done, let medication = event.medication, medication.tracksStock {
            medication.stockQuantity += medication.doseAmount
        }
        if let id = event.id, let entry = try mirrorEntry(for: id) {
            context.delete(entry)
        }
        context.delete(event)
        try context.save()
    }

    /// 타임라인 기록을 지우면 투약 기록도 함께 취소한다.
    public func undo(mirror entry: CDEntry) throws {
        guard case .dose(let dose) = entry.decodedPayload else { return }
        let request = CDDoseEvent.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", dose.doseEventID as CVarArg)
        if let event = try context.fetch(request).first {
            try undo(event)
        } else {
            context.delete(entry)
            try context.save()
        }
    }

    /// 투약 이벤트의 타임라인 사본을 만들거나 갱신한다. clientRequestID = 이벤트 ID라서 기기 간 중복이 합쳐진다.
    private func mirror(_ event: CDDoseEvent, medication: CDMedication) throws {
        guard let eventID = event.id, let medicationID = medication.id, let status = event.status else { return }
        let payload = EntryPayload.dose(.init(
            doseEventID: eventID, medicationID: medicationID, medicationName: medication.name ?? "",
            amount: medication.doseAmount, unit: medication.doseUnit ?? "", status: status,
            scheduledAt: event.scheduledAt, skipReason: event.skipReason))
        let entry: CDEntry
        if let existing = try mirrorEntry(for: eventID) {
            entry = existing
        } else {
            entry = context.insert(CDEntry.self, alongside: medication)
            entry.id = UUID()
            entry.clientRequestID = eventID
            entry.pet = medication.pet
            entry.createdAt = now()
            entry.authorName = event.completedBy
        }
        entry.kindRaw = EntryKind.dose.rawValue
        entry.payload = try JSONEncoder().encode(payload)
        entry.searchText = payload.searchableText
        entry.occurredAt = event.completedAt ?? now()
        entry.note = event.note
        entry.updatedAt = now()
        entry.updatedBy = event.completedBy
        entry.deletedAt = nil
    }

    private func mirrorEntry(for eventID: UUID) throws -> CDEntry? {
        let request = CDEntry.fetchRequest()
        request.predicate = NSPredicate(format: "clientRequestID == %@", eventID as CVarArg)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    private func findOrInsert(medication: CDMedication, scheduleID: UUID?, scheduledAt: Date?) throws -> CDDoseEvent {
        let id: UUID
        if let scheduleID, let scheduledAt {
            id = DoseEventID.make(scheduleID: scheduleID, scheduledAt: scheduledAt)
            let request = CDDoseEvent.fetchRequest()
            request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
            request.fetchLimit = 1
            if let existing = try context.fetch(request).first { return existing }
        } else {
            id = UUID()
        }
        let event = context.insert(CDDoseEvent.self, alongside: medication)
        event.id = id
        event.scheduleID = scheduleID
        event.scheduledAt = scheduledAt.map { Date(timeIntervalSince1970: $0.timeIntervalSince1970.rounded(.down)) }
        event.medication = medication
        event.createdAt = now()
        return event
    }
}
