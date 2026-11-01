import CoreData
import Foundation
import Testing
import KkoriDomain
@testable import KkoriPersistence

/// 공유 권한이 바뀌어 저장되지 않은 기록 보관함 (FR-SYN-03).
@MainActor
struct UnsavedRecordTests {
    let controller = PersistenceController(mode: .inMemory)
    var context: NSManagedObjectContext { controller.viewContext }
    let directory = FileManager.default.temporaryDirectory.appending(path: "unsaved-\(UUID().uuidString)", directoryHint: .isDirectory)

    func makeEntry(note: String = "산책 후 기침") throws -> CDEntry {
        let pet = try PetRepository(context: context).create(name: "콩이", species: .dog, homeTimeZone: .current)
        return try EntryRepository(context: context).create(
            EntryDraft(petID: pet.id!, payload: .walk(.init(durationMinutes: 20)), occurredAt: Date(timeIntervalSince1970: 1_800_000_000), note: note),
            author: "아빠")
    }

    @Test func emptyStoreLoadsNothing() {
        #expect(UnsavedRecordStore(directory: directory).load().isEmpty)
    }

    @Test func addKeepsEntryContent() throws {
        let entry = try makeEntry()
        let store = UnsavedRecordStore(directory: directory)
        #expect(try store.add([entry], at: Date(timeIntervalSince1970: 1_800_000_100)) == 1)
        let loaded = store.load()
        #expect(loaded.count == 1)
        #expect(loaded[0].id == entry.id)
        #expect(loaded[0].petName == "콩이")
        #expect(loaded[0].kind == EntryKind.walk.rawValue)
        #expect(loaded[0].note == "산책 후 기침")
        #expect(loaded[0].author == "아빠")
        #expect(loaded[0].payload == .walk(.init(durationMinutes: 20)))
    }

    @Test func addingSameEntryTwiceKeepsOne() throws {
        let entry = try makeEntry()
        let store = UnsavedRecordStore(directory: directory)
        _ = try store.add([entry], at: Date())
        #expect(try store.add([entry], at: Date()) == 0)
        #expect(store.load().count == 1)
    }

    @Test func survivesReopening() throws {
        let entry = try makeEntry()
        _ = try UnsavedRecordStore(directory: directory).add([entry], at: Date())
        #expect(UnsavedRecordStore(directory: directory).load().map(\.id) == [entry.id])
    }

    @Test func clearRemovesAll() throws {
        let store = UnsavedRecordStore(directory: directory)
        _ = try store.add([try makeEntry()], at: Date())
        try store.clear()
        #expect(store.load().isEmpty)
    }

    @Test func exportIsReadableJSON() throws {
        let store = UnsavedRecordStore(directory: directory)
        _ = try store.add([try makeEntry()], at: Date())
        let decoded = try JSONDecoder.kkori.decode([UnsavedRecord].self, from: try store.exportJSON())
        #expect(decoded.count == 1)
    }

    @Test func corruptFileLoadsAsEmptyForDisplay() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try Data("not json".utf8).write(to: directory.appending(path: UnsavedRecordStore.fileName))
        #expect(UnsavedRecordStore(directory: directory).load().isEmpty)
    }

    @Test func addDoesNotOverwriteUnreadableFile() throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let file = directory.appending(path: UnsavedRecordStore.fileName)
        try Data("not json".utf8).write(to: file)
        let store = UnsavedRecordStore(directory: directory)
        #expect(throws: (any Error).self) { try store.add([try makeEntry()], at: Date()) }
        #expect(try Data(contentsOf: file) == Data("not json".utf8))
    }
}
