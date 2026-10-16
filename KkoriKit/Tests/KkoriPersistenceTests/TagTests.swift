import CoreData
import Foundation
import Testing
import KkoriDomain
@testable import KkoriPersistence

@MainActor
struct TagRepositoryTests {
    let controller = PersistenceController(mode: .inMemory)
    var context: NSManagedObjectContext { controller.viewContext }

    @Test func createReusesSameNameCaseInsensitively() throws {
        let pet = try PetRepository(context: context).create(name: "콩이", species: .dog, homeTimeZone: .current)
        let repo = TagRepository(context: context)
        let a = try repo.findOrCreate(name: "Skin", petID: pet.id!)
        let b = try repo.findOrCreate(name: " skin ", petID: pet.id!)
        #expect(a.objectID == b.objectID)
    }

    @Test func assigningAndFilteringByTag() throws {
        let pet = try PetRepository(context: context).create(name: "콩이", species: .dog, homeTimeZone: .current)
        let entries = EntryRepository(context: context)
        let tagged = try entries.create(EntryDraft(petID: pet.id!, payload: .note(.init(title: "가려움")), occurredAt: Date()), author: "엄마")
        _ = try entries.create(EntryDraft(petID: pet.id!, payload: .walk(.init()), occurredAt: Date()), author: "아빠")
        let tag = try TagRepository(context: context).findOrCreate(name: "피부", petID: pet.id!)
        try TagRepository(context: context).setTags([tag], on: tagged)
        #expect(try context.fetch(EntryRepository.timelineRequest(petIDs: nil, tagIDs: [tag.id!])).count == 1)
        #expect(try context.fetch(EntryRepository.timelineRequest(petIDs: nil, authors: ["아빠"])).count == 1)
    }

    @Test func deletingTagDetachesButKeepsEntries() throws {
        let pet = try PetRepository(context: context).create(name: "콩이", species: .dog, homeTimeZone: .current)
        let entry = try EntryRepository(context: context).create(EntryDraft(petID: pet.id!, payload: .walk(.init()), occurredAt: Date()), author: nil)
        let repo = TagRepository(context: context)
        let tag = try repo.findOrCreate(name: "산책로A", petID: pet.id!)
        try repo.setTags([tag], on: entry)
        try repo.delete(tag)
        #expect(entry.tags?.isEmpty ?? true)
        #expect(try context.count(for: CDEntry.fetchRequest()) == 1)
    }

    @Test func renameRejectsBlank() throws {
        let pet = try PetRepository(context: context).create(name: "콩이", species: .dog, homeTimeZone: .current)
        let repo = TagRepository(context: context)
        let tag = try repo.findOrCreate(name: "a", petID: pet.id!)
        #expect(throws: PersistenceError.invalidInput("name")) { try repo.rename(tag, to: "  ") }
    }
}
