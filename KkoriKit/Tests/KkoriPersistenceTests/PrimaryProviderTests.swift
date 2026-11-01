import CoreData
import Foundation
import Testing
import KkoriDomain
@testable import KkoriPersistence

/// 주치의 병원 지정 (FR-PET-05).
@MainActor
struct PrimaryProviderTests {
    let controller = PersistenceController(mode: .inMemory)
    var context: NSManagedObjectContext { controller.viewContext }

    func makePet(_ name: String = "콩이") throws -> CDPet {
        try PetRepository(context: context).create(name: name, species: .dog, homeTimeZone: .current)
    }

    @Test func setAndReadPrimaryProvider() throws {
        let pet = try makePet()
        let provider = try ProviderRepository(context: context).create(petID: pet.id!, name: "행복동물병원")
        try PetRepository(context: context).setPrimaryProvider(provider, for: pet)
        #expect(pet.primaryProviderID == provider.id)
        #expect(pet.primaryProvider == provider)
    }

    @Test func clearingPrimaryProvider() throws {
        let pet = try makePet()
        let provider = try ProviderRepository(context: context).create(petID: pet.id!, name: "행복동물병원")
        let repo = PetRepository(context: context)
        try repo.setPrimaryProvider(provider, for: pet)
        try repo.setPrimaryProvider(nil, for: pet)
        #expect(pet.primaryProviderID == nil)
        #expect(pet.primaryProvider == nil)
    }

    @Test func deletedProviderIsNotPrimary() throws {
        let pet = try makePet()
        let providers = ProviderRepository(context: context)
        let provider = try providers.create(petID: pet.id!, name: "행복동물병원")
        try PetRepository(context: context).setPrimaryProvider(provider, for: pet)
        try providers.softDelete(provider)
        #expect(pet.primaryProvider == nil)
    }

    @Test func providerOfAnotherPetIsRejected() throws {
        let kong = try makePet("콩이")
        let dubu = try makePet("두부")
        let dubuProvider = try ProviderRepository(context: context).create(petID: dubu.id!, name: "두부 병원")
        #expect(throws: PersistenceError.invalidInput("provider")) {
            try PetRepository(context: context).setPrimaryProvider(dubuProvider, for: kong)
        }
        #expect(kong.primaryProviderID == nil)
    }

    @Test func readOnlyPetCannotChangePrimary() throws {
        let pet = try makePet()
        let provider = try ProviderRepository(context: context).create(petID: pet.id!, name: "행복동물병원")
        #expect(throws: PersistenceError.readOnly) {
            try PetRepository(context: context, permissions: ReadOnlyPermissions()).setPrimaryProvider(provider, for: pet)
        }
    }
}
