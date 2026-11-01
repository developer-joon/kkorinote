import CloudKit
import CoreData
import Foundation

/// 공유 권한이 바뀌어 CloudKit이 거부한 기록 찾기 (FR-SYN-03).
/// 다루는 경우: 참여자가 "보기만"으로 바뀐 뒤 기기에서 쓴 기록(레코드별 permissionFailure).
/// 공유가 끝나거나 참여자가 제외되면 영역 단위 오류가 오고 원본이 먼저 지워질 수 있어 여기서 잡지 못한다.
public enum RejectedRecords {
    static let permissionCodes: Set<CKError.Code> = [.permissionFailure, .participantMayNeedVerification]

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
        // 객체 ID만 가져와 한 번에 레코드 ID로 바꾸고, 일치하는 것만 객체로 연다.
        let request = NSFetchRequest<NSManagedObjectID>(entityName: "CDEntry")
        request.resultType = .managedObjectIDResultType
        request.predicate = NSPredicate(format: "deletedAt == nil")
        request.affectedStores = [shared]
        let ids = (try? controller.viewContext.fetch(request)) ?? []
        let recordIDs = controller.container.recordIDs(for: ids)
        return ids.compactMap { id in
            guard let recordID = recordIDs[id], names.contains(recordID.recordName) else { return nil }
            return controller.viewContext.object(with: id) as? CDEntry
        }
    }
}
