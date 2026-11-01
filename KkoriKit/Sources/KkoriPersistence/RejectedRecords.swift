import CloudKit
import CoreData
import Foundation

/// 공유 권한이 바뀌어 CloudKit이 거부한 기록 찾기 (FR-SYN-03).
public enum RejectedRecords {
    static let permissionCodes: Set<CKError.Code> = [.permissionFailure, .participantMayNeedVerification]

    public static func isPermissionFailure(_ error: Error) -> Bool {
        guard let ckError = error as? CKError else { return false }
        if permissionCodes.contains(ckError.code) { return true }
        return !recordIDs(in: ckError).isEmpty
    }

    /// 부분 실패 안에서 권한 오류로 거부된 레코드 ID.
    public static func recordIDs(in error: Error) -> Set<CKRecord.ID> {
        guard let ckError = error as? CKError, ckError.code == .partialFailure else { return [] }
        let items = ckError.partialErrorsByItemID ?? [:]
        return Set(items.compactMap { key, value -> CKRecord.ID? in
            guard let id = key as? CKRecord.ID, let inner = value as? CKError, permissionCodes.contains(inner.code) else { return nil }
            return id
        })
    }

    /// 거부된 레코드(레코드 이름)에 해당하는 공유 저장소의 기록. 레코드 이름은 컨테이너가 객체마다 정한 것이라 객체 쪽에서 대조한다.
    public static func entries(forRecordNames names: Set<String>, controller: PersistenceController) -> [CDEntry] {
        guard !names.isEmpty, let shared = controller.sharedStore else { return [] }
        let request = CDEntry.fetchRequest()
        request.predicate = NSPredicate(format: "deletedAt == nil")
        request.affectedStores = [shared]
        let candidates = (try? controller.viewContext.fetch(request)) ?? []
        return candidates.filter { entry in
            controller.container.recordID(for: entry.objectID).map { names.contains($0.recordName) } ?? false
        }
    }
}
