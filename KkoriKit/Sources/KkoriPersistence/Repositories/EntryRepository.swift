import CoreData
import Foundation
import KkoriDomain

/// 새 기록 입력값. `clientRequestID`는 저장 버튼 1회마다 1개 — 같은 값으로 다시 저장하면 무시된다 (FR-COM-01).
public struct EntryDraft: Sendable {
    public var clientRequestID: UUID
    public var petID: UUID
    public var payload: EntryPayload
    public var occurredAt: Date
    public var note: String?

    public init(clientRequestID: UUID = UUID(), petID: UUID, payload: EntryPayload, occurredAt: Date, note: String? = nil) {
        self.clientRequestID = clientRequestID
        self.petID = petID
        self.payload = payload
        self.occurredAt = occurredAt
        self.note = note
    }
}

public struct EntryRepository {
    public static let maxNoteLength = 5000

    let context: NSManagedObjectContext
    let permissions: WritePermissionChecking
    let now: () -> Date

    public init(context: NSManagedObjectContext, permissions: WritePermissionChecking = AllowAllPermissions(), now: @escaping () -> Date = Date.init) {
        self.context = context
        self.permissions = permissions
        self.now = now
    }

    /// 타임라인 조회. `petIDs`가 nil이면 모든 반려동물, 삭제된 기록·삭제된 반려동물은 제외한다.
    public static func timelineRequest(
        petIDs: [UUID]?, kinds: [EntryKind]? = nil, search: String? = nil, range: DateInterval? = nil,
        tagIDs: [UUID]? = nil, authors: [String]? = nil
    ) -> NSFetchRequest<CDEntry> {
        var predicates = [NSPredicate(format: "deletedAt == nil AND pet.deletedAt == nil")]
        if let tagIDs, !tagIDs.isEmpty { predicates.append(NSPredicate(format: "ANY tags.id IN %@", tagIDs)) }
        if let authors, !authors.isEmpty { predicates.append(NSPredicate(format: "authorName IN %@", authors)) }
        if let petIDs { predicates.append(NSPredicate(format: "pet.id IN %@", petIDs)) }
        if let kinds { predicates.append(NSPredicate(format: "kindRaw IN %@", kinds.map(\.rawValue))) }
        if let range {
            predicates.append(NSPredicate(format: "occurredAt >= %@ AND occurredAt < %@", range.start as NSDate, range.end as NSDate))
        }
        if let search = search?.trimmingCharacters(in: .whitespacesAndNewlines), !search.isEmpty {
            predicates.append(NSPredicate(format: "searchText CONTAINS[cd] %@ OR note CONTAINS[cd] %@", search, search))
        }
        let request = CDEntry.fetchRequest()
        request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        request.sortDescriptors = [NSSortDescriptor(key: "occurredAt", ascending: false)]
        request.fetchBatchSize = 50
        return request
    }

    @discardableResult
    public func create(_ draft: EntryDraft, author: String?) throws -> CDEntry {
        if let existing = try entry(clientRequestID: draft.clientRequestID) {
            return existing
        }
        guard let pet = try PetRepository(context: context).pet(id: draft.petID) else { throw PersistenceError.notFound }
        guard permissions.canWrite(pet) else { throw PersistenceError.readOnly }

        let entry = context.insert(CDEntry.self, alongside: pet)
        let date = now()
        entry.id = UUID()
        entry.clientRequestID = draft.clientRequestID
        entry.pet = pet
        entry.authorName = author
        entry.updatedBy = author
        entry.createdAt = date
        entry.updatedAt = date
        try apply(payload: draft.payload, occurredAt: draft.occurredAt, note: draft.note, to: entry)
        try context.save()
        return entry
    }

    public func update(_ entry: CDEntry, payload: EntryPayload, occurredAt: Date, note: String?, editor: String?) throws {
        guard permissions.canWrite(entry) else { throw PersistenceError.readOnly }
        var changed: [String] = []
        if entry.decodedPayload != payload { changed.append("payload") }
        if entry.occurredAt != occurredAt { changed.append("occurredAt") }
        if normalized(entry.note) != normalized(note) { changed.append("note") }
        guard !changed.isEmpty else { return }

        try apply(payload: payload, occurredAt: occurredAt, note: note, to: entry)
        let date = now()
        entry.revision += 1
        entry.updatedAt = date
        entry.updatedBy = editor
        let log = ChangeLog.appending(.init(at: date, by: editor, fields: changed), to: entry.decodedChangeLog)
        entry.changeLog = try JSONEncoder.kkori.encode(log)
        try context.save()
    }

    public func softDelete(_ entry: CDEntry) throws {
        guard permissions.canWrite(entry) else { throw PersistenceError.readOnly }
        entry.deletedAt = now()
        try context.save()
    }

    public func restore(_ entry: CDEntry) throws {
        guard permissions.canWrite(entry) else { throw PersistenceError.readOnly }
        entry.deletedAt = nil
        try context.save()
    }

    /// 필터에 쓸 작성자 이름 목록.
    public func authorNames() throws -> [String] {
        let request = NSFetchRequest<NSDictionary>(entityName: "CDEntry")
        request.resultType = .dictionaryResultType
        request.propertiesToFetch = ["authorName"]
        request.returnsDistinctResults = true
        request.predicate = NSPredicate(format: "authorName != nil AND deletedAt == nil")
        return try context.fetch(request).compactMap { $0["authorName"] as? String }.sorted()
    }

    /// 같은 반려동물·같은 유형의 가장 최근 기록 시각 (빠른 기록 중복 경고, FR-ENT-06).
    public func lastCreatedAt(petID: UUID, kind: EntryKind) throws -> Date? {
        let request = CDEntry.fetchRequest()
        request.predicate = NSPredicate(format: "pet.id == %@ AND kindRaw == %@ AND deletedAt == nil", petID as CVarArg, kind.rawValue)
        request.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: false)]
        request.fetchLimit = 1
        return try context.fetch(request).first?.createdAt
    }

    /// 빠른 기록 기본값: 같은 유형의 마지막 값을 다시 쓴다 (FEATURE_SPEC §3.1).
    public func lastPayload(petID: UUID, kind: EntryKind) throws -> EntryPayload? {
        let request = CDEntry.fetchRequest()
        request.predicate = NSPredicate(format: "pet.id == %@ AND kindRaw == %@ AND deletedAt == nil", petID as CVarArg, kind.rawValue)
        request.sortDescriptors = [NSSortDescriptor(key: "occurredAt", ascending: false)]
        request.fetchLimit = 1
        return try context.fetch(request).first?.decodedPayload
    }

    // MARK: - Private

    private func entry(clientRequestID: UUID) throws -> CDEntry? {
        let request = CDEntry.fetchRequest()
        request.predicate = NSPredicate(format: "clientRequestID == %@", clientRequestID as CVarArg)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    private func apply(payload: EntryPayload, occurredAt: Date, note: String?, to entry: CDEntry) throws {
        let note = normalized(note)
        if let note, note.count > Self.maxNoteLength { throw PersistenceError.invalidInput("note") }
        entry.kindRaw = payload.kind.rawValue
        entry.payload = try JSONEncoder().encode(payload)
        entry.searchText = payload.searchableText
        entry.occurredAt = occurredAt
        entry.note = note
    }

    private func normalized(_ note: String?) -> String? {
        guard let trimmed = note?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else { return nil }
        return trimmed
    }
}
