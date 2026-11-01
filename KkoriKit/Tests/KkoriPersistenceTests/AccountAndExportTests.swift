import CoreData
import Foundation
import Testing
import KkoriDomain
@testable import KkoriPersistence

@MainActor
struct AccountSettingsTests {
    let controller = PersistenceController(mode: .inMemory)

    @Test func currentCreatesOnceAndKeepsToken() throws {
        let repo = AccountSettingsRepository(context: controller.viewContext)
        let first = try repo.current()
        let second = try repo.current()
        #expect(first.objectID == second.objectID)
        #expect(first.appAccountToken != nil)
    }

    @Test func duplicatesFromSyncMergeToEarliest() throws {
        let context = controller.viewContext
        for offset in [100.0, 0] {
            let s = CDAccountSettings(context: context)
            s.id = UUID()
            s.appAccountToken = UUID()
            s.createdAt = Date(timeIntervalSince1970: offset)
        }
        try context.save()
        let kept = try AccountSettingsRepository(context: context).current()
        #expect(kept.createdAt == Date(timeIntervalSince1970: 0))
        #expect(try context.count(for: CDAccountSettings.fetchRequest()) == 1)
    }

    @Test func deletionGracePeriod() throws {
        let repo = AccountSettingsRepository(context: controller.viewContext)
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        try repo.requestDeletion(at: now)
        #expect(try repo.deletionDueDate() == now.addingTimeInterval(7 * 86_400))
        #expect(try !repo.isDeletionDue(now: now.addingTimeInterval(6 * 86_400)))
        #expect(try repo.isDeletionDue(now: now.addingTimeInterval(7 * 86_400 + 1)))
        try repo.cancelDeletion()
        #expect(try repo.deletionDueDate() == nil)
    }

    @Test func wipeRemovesEverything() throws {
        let context = controller.viewContext
        let pet = try PetRepository(context: context).create(name: "콩이", species: .dog, homeTimeZone: .current)
        _ = try EntryRepository(context: context).create(EntryDraft(petID: pet.id!, payload: .walk(.init()), occurredAt: Date()), author: nil)
        _ = try AccountSettingsRepository(context: context).current()
        try DataWiper.deleteAllObjects(in: context)
        for name in ManagedModel.shared.entities.compactMap(\.name) {
            #expect(try context.count(for: NSFetchRequest<NSManagedObject>(entityName: name)) == 0)
        }
    }
}

@MainActor
struct ExportTests {
    let controller = PersistenceController(mode: .inMemory)

    @Test func exportIncludesPetsEntriesMedicationsAndSkipsDeleted() throws {
        let context = controller.viewContext
        let pet = try PetRepository(context: context).create(name: "콩이", species: .dog, homeTimeZone: TimeZone(identifier: "Asia/Seoul")!)
        let entries = EntryRepository(context: context)
        _ = try entries.create(EntryDraft(petID: pet.id!, payload: .walk(.init(durationMinutes: 20)), occurredAt: Date(), note: "산책"), author: "엄마")
        let deleted = try entries.create(EntryDraft(petID: pet.id!, payload: .note(.init()), occurredAt: Date()), author: nil)
        try entries.softDelete(deleted)
        let med = try MedicationRepository(context: context).create(petID: pet.id!, name: "약", doseAmount: 1, doseUnit: "정")
        _ = try MedicationRepository(context: context).addSchedule(to: med, rule: .daily(times: [.init(hour: 8, minute: 0)]),
                                                                    startDate: .init(year: 2026, month: 10, day: 1), endDate: nil)

        let document = try ExportBuilder.document(pets: [pet], exportedAt: Date(timeIntervalSince1970: 0))
        #expect(document.schemaVersion == ExportDocument.currentSchemaVersion)
        #expect(document.pets.count == 1)
        #expect(document.pets[0].entries.count == 1)
        #expect(document.pets[0].entries[0].note == "산책")
        #expect(document.pets[0].medications[0].schedules.count == 1)
        let json = try ExportBuilder.json(document)
        let decoded = try JSONDecoder.kkori.decode(ExportDocument.self, from: json)
        #expect(decoded.pets[0].name == "콩이")
    }

    @Test func exportIncludesPrimaryProvider() throws {
        let context = controller.viewContext
        let pet = try PetRepository(context: context).create(name: "콩이", species: .dog, homeTimeZone: .current)
        let provider = try ProviderRepository(context: context).create(petID: pet.id!, name: "행복동물병원")
        try PetRepository(context: context).setPrimaryProvider(provider, for: pet)
        let document = try ExportBuilder.document(pets: [pet], exportedAt: Date(timeIntervalSince1970: 0))
        #expect(document.pets[0].primaryProviderID == provider.id)
    }

    @Test func csvEscapesQuotesCommasAndNewlines() {
        #expect(CSV.row(["a", "b,c", "say \"hi\"", "line\nbreak"]) == "a,\"b,c\",\"say \"\"hi\"\"\",\"line\nbreak\"")
    }

    @Test func csvNeutralizesFormulaInjection() {
        #expect(CSV.row(["=1+1", "+cmd", "-2", "@x"]) == "'=1+1,'+cmd,'-2,'@x")
    }
}
