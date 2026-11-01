import CoreData
import Foundation
import KkoriDomain

public struct PetRepository {
    let context: NSManagedObjectContext
    let permissions: WritePermissionChecking
    let now: () -> Date

    public init(context: NSManagedObjectContext, permissions: WritePermissionChecking = AllowAllPermissions(), now: @escaping () -> Date = Date.init) {
        self.context = context
        self.permissions = permissions
        self.now = now
    }

    /// 삭제되지 않은 반려동물. 추모 반려동물은 맨 뒤로 정렬한다 (UF-10).
    public static func visiblePetsRequest() -> NSFetchRequest<CDPet> {
        let request = CDPet.fetchRequest()
        request.predicate = NSPredicate(format: "deletedAt == nil")
        request.sortDescriptors = [
            NSSortDescriptor(key: "statusRaw", ascending: true), // "active" < "memorial"
            NSSortDescriptor(key: "sortOrder", ascending: true),
            NSSortDescriptor(key: "createdAt", ascending: true),
        ]
        return request
    }

    public func pet(id: UUID) throws -> CDPet? {
        let request = CDPet.fetchRequest()
        request.predicate = NSPredicate(format: "id == %@", id as CVarArg)
        request.fetchLimit = 1
        return try context.fetch(request).first
    }

    public func activePetCount() throws -> Int {
        let request = CDPet.fetchRequest()
        request.predicate = NSPredicate(format: "deletedAt == nil AND statusRaw == %@", PetStatus.active.rawValue)
        return try context.count(for: request)
    }

    @discardableResult
    public func create(name: String, species: Species, homeTimeZone: TimeZone, speciesOther: String? = nil) throws -> CDPet {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (1...30).contains(trimmed.count) else { throw PersistenceError.invalidInput("name") }
        let pet = CDPet(context: context)
        let date = now()
        pet.id = UUID()
        pet.name = trimmed
        pet.species = species
        pet.speciesOther = species == .other ? speciesOther : nil
        pet.homeTimeZoneID = homeTimeZone.identifier
        pet.status = .active
        pet.sortOrder = Int64(try context.count(for: CDPet.fetchRequest()))
        pet.createdAt = date
        pet.updatedAt = date
        try context.save()
        return pet
    }

    /// 프로필 편집 후 저장. 편집 내용은 호출자가 객체에 직접 반영한다.
    public func saveEdits(_ pet: CDPet) throws {
        guard permissions.canWrite(pet) else {
            context.rollback()
            throw PersistenceError.readOnly
        }
        if let name = pet.name?.trimmingCharacters(in: .whitespacesAndNewlines) {
            guard (1...30).contains(name.count) else { throw PersistenceError.invalidInput("name") }
            pet.name = name
        }
        if let birth = pet.birthLocalDate, birth > LocalDate(now(), in: pet.homeTimeZone) {
            throw PersistenceError.invalidInput("birthDate")
        }
        pet.updatedAt = now()
        try context.saveIfNeeded()
    }

    public func setMemorial(_ pet: CDPet, on date: LocalDate?) throws {
        guard permissions.canWrite(pet) else { throw PersistenceError.readOnly }
        pet.status = .memorial
        pet.memorialDate = date?.isoString
        pet.updatedAt = now()
        try context.save()
    }

    public func endMemorial(_ pet: CDPet) throws {
        guard permissions.canWrite(pet) else { throw PersistenceError.readOnly }
        pet.status = .active
        pet.memorialDate = nil
        pet.updatedAt = now()
        try context.save()
    }

    /// 주치의 병원 지정·해제 (FR-PET-05). 같은 반려동물의 병원만 지정할 수 있다.
    public func setPrimaryProvider(_ provider: CDProvider?, for pet: CDPet) throws {
        guard permissions.canWrite(pet) else { throw PersistenceError.readOnly }
        if let provider, provider.pet != pet || provider.deletedAt != nil {
            throw PersistenceError.invalidInput("provider")
        }
        pet.primaryProviderID = provider?.id
        pet.updatedAt = now()
        try context.save()
    }

    /// 휴지통으로 이동(30일 후 영구 삭제, FR-PET-08).
    public func softDelete(_ pet: CDPet, at date: Date? = nil) throws {
        guard permissions.canWrite(pet) else { throw PersistenceError.readOnly }
        pet.deletedAt = date ?? now()
        try context.save()
    }

    public func restore(_ pet: CDPet) throws {
        pet.deletedAt = nil
        try context.save()
    }

    public func move(_ pets: [CDPet]) throws {
        for (index, pet) in pets.enumerated() where pet.sortOrder != Int64(index) {
            pet.sortOrder = Int64(index)
        }
        try context.saveIfNeeded()
    }

    /// 삭제 확인 화면에 보여줄 영향 범위 (FEATURE_SPEC §0.3).
    public struct Impact: Equatable, Sendable {
        public var entries: Int
        public var medications: Int
        public var attachments: Int
    }

    public func impact(of pet: CDPet) -> Impact {
        let entries = (pet.entries ?? []).filter { $0.deletedAt == nil }
        return Impact(
            entries: entries.count,
            medications: (pet.medications ?? []).filter { $0.deletedAt == nil }.count,
            attachments: entries.reduce(0) { $0 + $1.liveAttachments.count }
        )
    }
}
