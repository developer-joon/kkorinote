import CoreData
import Foundation

/// 사용자 태그 (FR-ENT-07). 공유 단위를 지키기 위해 반려동물마다 따로 둔다. 삭제하면 기록에서만 떨어진다.
public struct TagRepository {
    let context: NSManagedObjectContext
    let permissions: WritePermissionChecking

    public init(context: NSManagedObjectContext, permissions: WritePermissionChecking = AllowAllPermissions()) {
        self.context = context
        self.permissions = permissions
    }

    public static func tagsRequest(petIDs: [UUID]?) -> NSFetchRequest<CDTag> {
        var predicates = [NSPredicate(format: "deletedAt == nil AND pet.deletedAt == nil")]
        if let petIDs { predicates.append(NSPredicate(format: "pet.id IN %@", petIDs)) }
        let request = CDTag.fetchRequest()
        request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        request.sortDescriptors = [NSSortDescriptor(key: "name", ascending: true)]
        return request
    }

    public func findOrCreate(name: String, petID: UUID) throws -> CDTag {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 30 else { throw PersistenceError.invalidInput("name") }
        let request = Self.tagsRequest(petIDs: [petID])
        if let existing = try context.fetch(request).first(where: { $0.name?.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return existing
        }
        guard let pet = try PetRepository(context: context).pet(id: petID) else { throw PersistenceError.notFound }
        guard permissions.canWrite(pet) else { throw PersistenceError.readOnly }
        let tag = context.insert(CDTag.self, alongside: pet)
        tag.id = UUID()
        tag.name = trimmed
        tag.pet = pet
        tag.createdAt = Date()
        tag.updatedAt = Date()
        try context.save()
        return tag
    }

    public func setTags(_ tags: [CDTag], on entry: CDEntry) throws {
        guard permissions.canWrite(entry) else { throw PersistenceError.readOnly }
        entry.tags = Set(tags.filter { $0.pet == entry.pet })
        entry.updatedAt = Date()
        try context.save()
    }

    public func rename(_ tag: CDTag, to name: String) throws {
        guard permissions.canWrite(tag) else { throw PersistenceError.readOnly }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 30 else { throw PersistenceError.invalidInput("name") }
        tag.name = trimmed
        tag.updatedAt = Date()
        try context.save()
    }

    public func delete(_ tag: CDTag) throws {
        guard permissions.canWrite(tag) else { throw PersistenceError.readOnly }
        tag.entries = []
        context.delete(tag)
        try context.save()
    }
}
