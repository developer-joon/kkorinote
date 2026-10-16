import CoreData
import Foundation
import Testing
import KkoriDomain
@testable import KkoriPersistence

@MainActor
struct AppointmentRepositoryTests {
    let controller = PersistenceController(mode: .inMemory)
    var context: NSManagedObjectContext { controller.viewContext }

    func makePet() throws -> CDPet {
        try PetRepository(context: context).create(name: "콩이", species: .dog, homeTimeZone: .current)
    }

    @Test func completingCreatesVisitEntryAndNextRepeat() throws {
        let pet = try makePet()
        let repo = AppointmentRepository(context: context)
        let when = Date(timeIntervalSince1970: 1_800_000_000)
        let appointment = try repo.create(petID: pet.id!, type: .checkup, title: "정기 검진", at: when, providerID: nil, repeatMonths: 6)
        let result = try repo.complete(appointment, visit: .init(type: .checkup, diagnosis: "이상 없음", cost: 30000), note: nil, author: "엄마")
        #expect(appointment.status == .completed)
        #expect(appointment.visitEntryID == result.visit.id)
        #expect(result.visit.kind == .vetVisit)
        let next = try #require(result.next)
        #expect(next.status == .scheduled)
        #expect(Calendar.current.dateComponents([.month], from: when, to: next.scheduledAt!).month == 6)
    }

    @Test func upcomingExcludesCompletedAndCancelled() throws {
        let pet = try makePet()
        let repo = AppointmentRepository(context: context)
        let now = Date()
        let a = try repo.create(petID: pet.id!, type: .checkup, title: "A", at: now.addingTimeInterval(3600), providerID: nil, repeatMonths: 0)
        _ = try repo.create(petID: pet.id!, type: .dental, title: "B", at: now.addingTimeInterval(7200), providerID: nil, repeatMonths: 0)
        try repo.cancel(a)
        let upcoming = try context.fetch(AppointmentRepository.scheduledRequest(petIDs: nil))
        #expect(upcoming.map(\.title) == ["B"])
    }

    @Test func providerBelongsToPetForSharing() throws {
        let pet = try makePet()
        let provider = try ProviderRepository(context: context).create(petID: pet.id!, name: "행복동물병원", phone: "02-000-0000")
        #expect(provider.pet == pet)
    }

    @Test func attachmentsCountExcludesDeleted() throws {
        let pet = try makePet()
        let entry = try EntryRepository(context: context).create(EntryDraft(petID: pet.id!, payload: .note(.init()), occurredAt: Date()), author: nil)
        let repo = AttachmentRepository(context: context)
        let a = try repo.add(to: entry, data: Data([1, 2, 3]), thumbnail: nil, contentType: "public.heic", documentType: .photo, title: nil)
        _ = try repo.add(to: entry, data: Data([4]), thumbnail: nil, contentType: "com.adobe.pdf", documentType: .labResult, title: "혈액검사")
        #expect(try repo.liveCount() == 2)
        try repo.softDelete(a)
        #expect(try repo.liveCount() == 1)
    }
}
