import CoreData
import Foundation
import KkoriDomain
import KkoriPersistence

/// 전체 데이터 내보내기 (FR-SET-05, 무료). data.json + entries.csv + attachments/ → zip.
enum DataExportService {
    struct Progress: Sendable {
        var done: Int
        var total: Int
    }

    static func export(context: NSManagedObjectContext, weightUnit: WeightUnit) throws -> URL {
        let pets = try context.fetch(PetRepository.visiblePetsRequest())
        let document = try ExportBuilder.document(pets: pets)

        let root = TemporaryFiles.directory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        let folderName = "KkoriNote-\(Date().formatted(.iso8601.year().month().day()))"
        let folder = root.appending(path: folderName, directoryHint: .isDirectory)
        let attachmentsFolder = folder.appending(path: "attachments", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: attachmentsFolder, withIntermediateDirectories: true)

        try ExportBuilder.json(document).write(to: folder.appending(path: "data.json"), options: .completeFileProtection)

        var lines = [CSV.row(["occurred_at", "pet", "kind", "summary", "note", "author", "attachments"])]
        let formatter = ISO8601DateFormatter()
        formatter.timeZone = .current
        for pet in pets {
            let entries = (pet.entries ?? []).filter { $0.deletedAt == nil }.sorted { ($0.occurredAt ?? .distantPast) < ($1.occurredAt ?? .distantPast) }
            for entry in entries {
                for attachment in entry.liveAttachments {
                    if let data = attachment.data {
                        try data.write(to: folder.appending(path: ExportBuilder.fileName(for: attachment)), options: .completeFileProtection)
                    }
                }
                lines.append(CSV.row([
                    formatter.string(from: entry.occurredAt ?? Date()), pet.displayName, entry.kind?.rawValue ?? "",
                    entry.decodedPayload?.summary(weightUnit: weightUnit) ?? "", entry.note ?? "", entry.authorName ?? "",
                    entry.liveAttachments.map(ExportBuilder.fileName(for:)).joined(separator: " "),
                ]))
            }
        }
        try (Data([0xEF, 0xBB, 0xBF]) + Data(lines.joined(separator: "\r\n").utf8)).write(to: folder.appending(path: "entries.csv"), options: .completeFileProtection)
        try readme.write(to: folder.appending(path: "README.txt"), atomically: true, encoding: .utf8)
        return try zip(folder, into: root, name: "\(folderName).zip")
    }

    /// 시스템의 폴더 압축(NSFileCoordinator .forUploading)으로 zip을 만든다.
    private static func zip(_ folder: URL, into directory: URL, name: String) throws -> URL {
        var result: Result<URL, Error> = .failure(CocoaError(.fileWriteUnknown))
        var coordinatorError: NSError?
        NSFileCoordinator().coordinate(readingItemAt: folder, options: .forUploading, error: &coordinatorError) { zipped in
            let destination = directory.appending(path: name)
            do {
                try FileManager.default.copyItem(at: zipped, to: destination)
                result = .success(destination)
            } catch {
                result = .failure(error)
            }
        }
        if let coordinatorError { throw coordinatorError }
        try? FileManager.default.removeItem(at: folder)
        return try result.get()
    }

    private static let readme = """
    꼬리노트 데이터 내보내기 / KkoriNote data export

    data.json    모든 반려동물·기록·약·투약·일정 (schemaVersion 포함)
    entries.csv  기록 목록 (UTF-8, 엑셀 호환)
    attachments/ 첨부 사진·문서 원본 (data.json의 file 경로와 일치)

    이 파일에는 건강 관련 기록이 들어 있어요. 안전한 곳에 보관해 주세요.
    """
}
