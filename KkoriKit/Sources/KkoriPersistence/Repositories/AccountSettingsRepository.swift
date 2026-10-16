import CoreData
import Foundation

/// 개인 iCloud에만 있는 계정 설정 1건 (ADR-0003): 앱 식별 토큰, 전체 삭제 요청 시각.
public struct AccountSettingsRepository {
    public static let deletionGraceDays = 7
    let context: NSManagedObjectContext
    /// 개인 저장소. 지정하면 새 설정을 이 저장소에 넣는다(공유 저장소에 들어가지 않게).
    let store: NSPersistentStore?

    public init(context: NSManagedObjectContext, store: NSPersistentStore? = nil) {
        self.context = context
        self.store = store
    }

    /// 없으면 만든다. 동기화로 여러 개가 생겼으면 가장 먼저 만든 것만 남긴다.
    public func current() throws -> CDAccountSettings {
        let request = CDAccountSettings.fetchRequest()
        request.sortDescriptors = [NSSortDescriptor(key: "createdAt", ascending: true)]
        let all = try context.fetch(request)
        if let first = all.first {
            all.dropFirst().forEach(context.delete)
            try context.saveIfNeeded()
            return first
        }
        let settings = CDAccountSettings(context: context)
        if let store { context.assign(settings, to: store) }
        settings.id = UUID()
        settings.appAccountToken = UUID()
        settings.createdAt = Date()
        settings.updatedAt = Date()
        try context.save()
        return settings
    }

    public func requestDeletion(at date: Date = Date()) throws {
        let settings = try current()
        settings.deletionRequestedAt = date
        settings.updatedAt = Date()
        try context.save()
    }

    public func cancelDeletion() throws {
        let settings = try current()
        settings.deletionRequestedAt = nil
        settings.updatedAt = Date()
        try context.save()
    }

    public func deletionDueDate() throws -> Date? {
        try current().deletionRequestedAt.map { $0.addingTimeInterval(Double(Self.deletionGraceDays) * 86_400) }
    }

    public func isDeletionDue(now: Date = Date()) throws -> Bool {
        guard let due = try deletionDueDate() else { return false }
        return now >= due
    }
}

/// 전체 데이터 삭제 (FR-SET-06). CloudKit 영역 삭제는 앱의 DataDeletionService가 맡고, 여기서는 로컬 객체를 지운다.
public enum DataWiper {
    public static func deleteAllObjects(in context: NSManagedObjectContext) throws {
        for name in ManagedModel.shared.entities.compactMap(\.name) {
            let request = NSFetchRequest<NSManagedObject>(entityName: name)
            request.includesPropertyValues = false
            try context.fetch(request).forEach(context.delete)
        }
        try context.saveIfNeeded()
    }
}
