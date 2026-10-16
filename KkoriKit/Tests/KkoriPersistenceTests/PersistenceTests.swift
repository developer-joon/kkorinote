import CoreData
import Foundation
import Testing
import KkoriDomain
@testable import KkoriPersistence

@MainActor
struct EntryRepositoryTests {
    let controller = PersistenceController(mode: .inMemory)
    var context: NSManagedObjectContext { controller.viewContext }

    func makePet() throws -> CDPet {
        try PetRepository(context: context).create(name: "콩이", species: .dog, homeTimeZone: TimeZone(identifier: "Asia/Seoul")!)
    }

    @Test func sameClientRequestIDSavesOnce() throws {
        let pet = try makePet()
        let repo = EntryRepository(context: context)
        let draft = EntryDraft(petID: pet.id!, payload: .walk(.init()), occurredAt: Date())
        let first = try repo.create(draft, author: "엄마")
        let second = try repo.create(draft, author: "엄마")
        #expect(first.objectID == second.objectID)
        #expect(try context.count(for: CDEntry.fetchRequest()) == 1)
    }

    @Test func updateBumpsRevisionAndRecordsChangedFields() throws {
        let pet = try makePet()
        let repo = EntryRepository(context: context)
        let entry = try repo.create(EntryDraft(petID: pet.id!, payload: .walk(.init()), occurredAt: Date()), author: "엄마")
        try repo.update(entry, payload: .walk(.init(durationMinutes: 45)), occurredAt: entry.occurredAt!, note: "공원", editor: "아빠")
        #expect(entry.revision == 1)
        #expect(entry.decodedChangeLog.last?.fields.sorted() == ["note", "payload"])
        #expect(entry.decodedChangeLog.last?.by == "아빠")
        #expect(entry.updatedBy == "아빠")
    }

    @Test func softDeletedEntriesAreHiddenFromTimeline() throws {
        let pet = try makePet()
        let repo = EntryRepository(context: context)
        let entry = try repo.create(EntryDraft(petID: pet.id!, payload: .note(.init(title: "메모")), occurredAt: Date()), author: nil)
        try repo.softDelete(entry)
        #expect(try context.fetch(EntryRepository.timelineRequest(petIDs: [pet.id!])).isEmpty)
        try repo.restore(entry)
        #expect(try context.fetch(EntryRepository.timelineRequest(petIDs: [pet.id!])).count == 1)
    }

    @Test func searchMatchesNoteAndPayloadText() throws {
        let pet = try makePet()
        let repo = EntryRepository(context: context)
        _ = try repo.create(EntryDraft(petID: pet.id!, payload: .vaccination(.init(name: "광견병")), occurredAt: Date()), author: nil)
        _ = try repo.create(EntryDraft(petID: pet.id!, payload: .walk(.init()), occurredAt: Date(), note: "한강 산책"), author: nil)
        #expect(try context.fetch(EntryRepository.timelineRequest(petIDs: nil, search: "광견")).count == 1)
        #expect(try context.fetch(EntryRepository.timelineRequest(petIDs: nil, search: "한강")).count == 1)
    }

    @Test func readOnlyPetRejectsWrites() throws {
        let pet = try makePet()
        let repo = EntryRepository(context: context, permissions: DenyAllPermissions())
        #expect(throws: PersistenceError.readOnly) {
            try repo.create(EntryDraft(petID: pet.id!, payload: .walk(.init()), occurredAt: Date()), author: nil)
        }
    }
}

@MainActor
struct DoseRepositoryTests {
    let controller = PersistenceController(mode: .inMemory)
    var context: NSManagedObjectContext { controller.viewContext }

    func makeMedication() throws -> (CDMedication, CDDoseSchedule) {
        let pet = try PetRepository(context: context).create(name: "두부", species: .cat, homeTimeZone: .current)
        let meds = MedicationRepository(context: context)
        let med = try meds.create(petID: pet.id!, name: "약", doseAmount: 1, doseUnit: "정")
        let schedule = try meds.addSchedule(to: med, rule: .daily(times: [.init(hour: 8, minute: 0)]),
                                            startDate: LocalDate(year: 2026, month: 10, day: 14), endDate: nil)
        return (med, schedule)
    }

    @Test func completingTheSameDoseTwiceKeepsOneEventAndEarliestCompletion() throws {
        let (med, schedule) = try makeMedication()
        let repo = DoseRepository(context: context)
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        let first = try repo.complete(medication: med, scheduleID: schedule.id!, scheduledAt: due, at: due, by: "엄마")
        let second = try repo.complete(medication: med, scheduleID: schedule.id!, scheduledAt: due, at: due.addingTimeInterval(120), by: "아빠")
        #expect(first.alreadyCompletedBy == nil)
        #expect(second.alreadyCompletedBy == "엄마")
        #expect(try context.count(for: CDDoseEvent.fetchRequest()) == 1)
        #expect(second.event.completedBy == "엄마")
        #expect(second.event.id == DoseEventID.make(scheduleID: schedule.id!, scheduledAt: due))
    }

    @Test func deduplicatorMergesSyncedDuplicatesKeepingEarliestDone() throws {
        let (med, schedule) = try makeMedication()
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        let id = DoseEventID.make(scheduleID: schedule.id!, scheduledAt: due)
        for (offset, who) in [(300.0, "아빠"), (60.0, "엄마")] {
            let event = CDDoseEvent(context: context)
            event.id = id
            event.scheduleID = schedule.id
            event.scheduledAt = due
            event.statusRaw = DoseStatus.done.rawValue
            event.completedAt = due.addingTimeInterval(offset)
            event.completedBy = who
            event.medication = med
        }
        try context.save()
        try Deduplicator.run(in: context)
        let events = try context.fetch(CDDoseEvent.fetchRequest())
        #expect(events.count == 1)
        #expect(events.first?.completedBy == "엄마")
    }

    @Test func doneBeatsSkippedWhenMerging() throws {
        let (med, schedule) = try makeMedication()
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        let repo = DoseRepository(context: context)
        _ = try repo.skip(medication: med, scheduleID: schedule.id!, scheduledAt: due, at: due, by: "엄마", reason: nil)
        let result = try repo.complete(medication: med, scheduleID: schedule.id!, scheduledAt: due, at: due.addingTimeInterval(60), by: "아빠")
        #expect(result.event.status == .done)
        #expect(try context.count(for: CDDoseEvent.fetchRequest()) == 1)
    }

    @Test func completionMirrorsIntoTimelineAndUndoRemovesBoth() throws {
        let (med, schedule) = try makeMedication()
        let repo = DoseRepository(context: context)
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        let result = try repo.complete(medication: med, scheduleID: schedule.id!, scheduledAt: due, at: due, by: "엄마")
        let mirrors = try context.fetch(EntryRepository.timelineRequest(petIDs: nil, kinds: [.dose]))
        #expect(mirrors.count == 1)
        #expect(mirrors.first?.clientRequestID == result.event.id)
        try repo.undo(result.event)
        #expect(try context.count(for: CDDoseEvent.fetchRequest()) == 0)
        #expect(try context.count(for: CDEntry.fetchRequest()) == 0)
    }

    @Test func completionConsumesStockAndUndoRestoresIt() throws {
        let (med, schedule) = try makeMedication()
        med.tracksStock = true
        med.stockQuantity = 10
        let repo = DoseRepository(context: context)
        let due = Date(timeIntervalSince1970: 1_800_000_000)
        let result = try repo.complete(medication: med, scheduleID: schedule.id!, scheduledAt: due, at: due, by: nil)
        #expect(med.stockQuantity == 9)
        _ = try repo.complete(medication: med, scheduleID: schedule.id!, scheduledAt: due, at: due, by: nil)
        #expect(med.stockQuantity == 9)
        try repo.undo(result.event)
        #expect(med.stockQuantity == 10)
    }

    @Test func changingScheduleEndsOldOneAndKeepsPastEvents() throws {
        let (med, schedule) = try makeMedication()
        let meds = MedicationRepository(context: context)
        let newSchedule = try meds.replaceSchedule(schedule, rule: .daily(times: [.init(hour: 9, minute: 0)]),
                                                   effectiveFrom: LocalDate(year: 2026, month: 10, day: 20))
        #expect(schedule.endDate == "2026-10-19")
        #expect(newSchedule.startDate == "2026-10-20")
        #expect(med.activeSchedules.count == 2)
    }
}

@MainActor
struct PetRepositoryTests {
    let controller = PersistenceController(mode: .inMemory)

    @Test func memorialPetsAreExcludedFromActiveCount() throws {
        let repo = PetRepository(context: controller.viewContext)
        let a = try repo.create(name: "콩이", species: .dog, homeTimeZone: .current)
        _ = try repo.create(name: "두부", species: .cat, homeTimeZone: .current)
        try repo.setMemorial(a, on: LocalDate(year: 2026, month: 1, day: 1))
        #expect(try repo.activePetCount() == 1)
    }

    @Test func softDeletedPetIsHiddenAndPurgedAfterThirtyDays() throws {
        let repo = PetRepository(context: controller.viewContext)
        let pet = try repo.create(name: "콩이", species: .dog, homeTimeZone: .current)
        let now = Date()
        try repo.softDelete(pet, at: now)
        #expect(try controller.viewContext.fetch(PetRepository.visiblePetsRequest()).isEmpty)
        try TrashRepository(context: controller.viewContext).purge(now: now.addingTimeInterval(29 * 86_400))
        #expect(try controller.viewContext.count(for: CDPet.fetchRequest()) == 1)
        try TrashRepository(context: controller.viewContext).purge(now: now.addingTimeInterval(31 * 86_400))
        #expect(try controller.viewContext.count(for: CDPet.fetchRequest()) == 0)
    }
}

struct DenyAllPermissions: WritePermissionChecking {
    func canWrite(_ object: NSManagedObject) -> Bool { false }
}
