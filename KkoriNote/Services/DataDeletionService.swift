import CloudKit
import UserNotifications
import CoreData
import Foundation
import KkoriPersistence

/// 모든 데이터 삭제 (FR-SET-06, UF-08). 요청 후 7일 유예 동안 앱은 읽기 전용이고 언제든 취소할 수 있다.
/// 유예가 끝나면 로컬 데이터, 내 iCloud 데이터(내가 소유한 공유 포함)를 지우고 앱을 처음 상태로 되돌린다.
/// 공유받은 반려동물은 공유에서 나간다(상대 데이터는 지우지 않는다).
enum DataDeletionService {
    static func execute(env: AppEnvironment) async throws {
        let persistence = env.persistence
        let container = persistence.container
        if case .cloudKit = persistence.mode {
            if let privateStore = persistence.privateStore {
                // 개인 저장소의 기본 영역과 내가 만든 공유 영역을 모두 지운다.
                let shares = (try? container.fetchShares(in: privateStore)) ?? []
                for share in shares {
                    try await container.purgeObjectsAndRecordsInZone(with: share.recordID.zoneID, in: privateStore)
                }
                try await container.purgeObjectsAndRecordsInZone(
                    with: CKRecordZone.ID(zoneName: "com.apple.coredata.cloudkit.zone", ownerName: CKCurrentUserDefaultName),
                    in: privateStore)
            }
            if let sharedStore = persistence.sharedStore {
                // 공유받은 영역은 내 쪽에서만 지우면 공유에서 빠진다.
                let shares = (try? container.fetchShares(in: sharedStore)) ?? []
                for share in shares {
                    try await container.purgeObjectsAndRecordsInZone(with: share.recordID.zoneID, in: sharedStore)
                }
            }
        }
        try DataWiper.deleteAllObjects(in: env.context)
        await env.ai.deleteServerData()
        UNUserNotificationCenterRemoveAll()
        env.resetLocalState()
    }

    private static func UNUserNotificationCenterRemoveAll() {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }
}
