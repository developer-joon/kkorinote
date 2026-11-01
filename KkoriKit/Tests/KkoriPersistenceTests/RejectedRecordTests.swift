import CloudKit
import Foundation
import Testing
@testable import KkoriPersistence

/// CloudKit 오류에서 권한 때문에 거부된 레코드만 골라낸다 (FR-SYN-03).
struct RejectedRecordTests {
    let zone = CKRecordZone.ID(zoneName: "com.apple.coredata.cloudkit.share.X", ownerName: "_owner")

    func partial(_ items: [CKRecord.ID: CKError.Code]) -> CKError {
        let inner = items.mapValues { CKError($0) as Error }
        return CKError(.partialFailure, userInfo: [CKPartialErrorsByItemIDKey: inner])
    }

    @Test func permissionFailuresInsidePartialFailureAreRejected() {
        let a = CKRecord.ID(recordName: "a", zoneID: zone)
        let b = CKRecord.ID(recordName: "b", zoneID: zone)
        let c = CKRecord.ID(recordName: "c", zoneID: zone)
        let error = partial([a: .permissionFailure, b: .networkFailure, c: .participantMayNeedVerification])
        #expect(RejectedRecords.recordIDs(in: error) == [a, c])
    }

    @Test func networkOnlyFailureRejectsNothing() {
        let a = CKRecord.ID(recordName: "a", zoneID: zone)
        #expect(RejectedRecords.recordIDs(in: partial([a: .networkUnavailable])).isEmpty)
    }

    @Test func nonCloudKitErrorRejectsNothing() {
        #expect(RejectedRecords.recordIDs(in: CocoaError(.fileNoSuchFile)).isEmpty)
    }

    @Test func zoneLevelPermissionFailureIsRecognized() {
        #expect(RejectedRecords.isPermissionFailure(CKError(.permissionFailure)))
        #expect(!RejectedRecords.isPermissionFailure(CKError(.quotaExceeded)))
    }
}
