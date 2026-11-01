import CoreData
import Foundation
import KkoriDomain

/// 공유 권한이 바뀌어 iCloud에 저장되지 못한 기록의 사본 (FR-SYN-03).
/// 공유가 끝나면 공유 저장소의 원본은 사라지므로, 거부를 알게 된 시점에 내용을 이 기기 파일로 옮겨 둔다.
public struct UnsavedRecord: Codable, Equatable, Sendable, Identifiable {
    public var id: UUID
    public var petName: String
    public var kind: String
    public var occurredAt: Date
    public var payload: EntryPayload?
    public var note: String?
    public var author: String?
    /// 보관함에 옮긴 시각.
    public var savedAt: Date
}

/// 기기 로컬 JSON 파일 하나에 보관한다. iCloud 동기화 대상이 아니다(거부된 기록이므로). 기기 백업에는 포함된다.
public struct UnsavedRecordStore {
    public static let fileName = "unsaved-records.json"
    let fileURL: URL

    public init(directory: URL) {
        fileURL = directory.appending(path: Self.fileName)
    }

    /// 화면 표시용. 파일이 없거나 읽을 수 없으면 빈 목록.
    public func load() -> [UnsavedRecord] {
        (try? stored()) ?? []
    }

    /// 파일이 없으면 빈 목록, 있는데 읽을 수 없으면 오류(덮어써서 사본을 잃지 않도록).
    func stored() throws -> [UnsavedRecord] {
        guard FileManager.default.fileExists(atPath: fileURL.path) else { return [] }
        return try JSONDecoder.kkori.decode([UnsavedRecord].self, from: Data(contentsOf: fileURL))
    }

    /// 기록 사본을 추가한다. 이미 있는 기록(id 기준)은 건너뛴다. 새로 추가한 개수를 반환한다.
    @discardableResult
    public func add(_ entries: [CDEntry], at date: Date) throws -> Int {
        var records = try stored()
        let existing = Set(records.map(\.id))
        let added = entries.compactMap { entry -> UnsavedRecord? in
            guard let id = entry.id, !existing.contains(id) else { return nil }
            return UnsavedRecord(
                id: id, petName: entry.pet?.displayName ?? "", kind: entry.kindRaw ?? "",
                occurredAt: entry.occurredAt ?? date, payload: entry.decodedPayload, note: entry.note,
                author: entry.authorName, savedAt: date)
        }
        guard !added.isEmpty else { return 0 }
        records.append(contentsOf: added)
        try write(records)
        return added.count
    }

    public func clear() throws {
        if FileManager.default.fileExists(atPath: fileURL.path) {
            try FileManager.default.removeItem(at: fileURL)
        }
    }

    /// 공유·저장용 JSON.
    public func exportJSON() throws -> Data {
        try JSONEncoder.kkori.encode(load())
    }

    private func write(_ records: [UnsavedRecord]) throws {
        try FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try JSONEncoder.kkori.encode(records).write(to: fileURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }
}
