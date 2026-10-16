import CoreData
import Foundation

/// 휴지통 (FR-SET-09, FR-COM-02). 30일이 지난 soft delete 항목을 영구 삭제한다.
public struct TrashRepository {
    public static let retentionDays = 30
    let context: NSManagedObjectContext

    public init(context: NSManagedObjectContext) {
        self.context = context
    }

    public static func deletedEntriesRequest() -> NSFetchRequest<CDEntry> {
        let request = CDEntry.fetchRequest()
        request.predicate = NSPredicate(format: "deletedAt != nil")
        request.sortDescriptors = [NSSortDescriptor(key: "deletedAt", ascending: false)]
        return request
    }

    public static func deletedPetsRequest() -> NSFetchRequest<CDPet> {
        let request = CDPet.fetchRequest()
        request.predicate = NSPredicate(format: "deletedAt != nil")
        request.sortDescriptors = [NSSortDescriptor(key: "deletedAt", ascending: false)]
        return request
    }

    public func purge(now: Date = Date()) throws {
        let cutoff = now.addingTimeInterval(-Double(Self.retentionDays) * 86_400) as NSDate
        let predicate = NSPredicate(format: "deletedAt != nil AND deletedAt < %@", cutoff)
        for entityName in ["CDPet", "CDEntry", "CDMedication", "CDDoseSchedule", "CDAppointment", "CDProvider", "CDAttachment", "CDTag", "CDReminder"] {
            let request = NSFetchRequest<NSManagedObject>(entityName: entityName)
            request.predicate = predicate
            // 개별 delete: 관계 cascade 규칙과 CloudKit 내보내기가 적용되도록 배치 삭제를 쓰지 않는다.
            try context.fetch(request).forEach(context.delete)
        }
        try context.saveIfNeeded()
    }

    public func deletePermanently(_ object: NSManagedObject) throws {
        context.delete(object)
        try context.save()
    }
}
