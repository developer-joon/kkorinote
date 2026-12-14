import CloudKit
import CoreData
import Foundation
import KkoriPersistence
import Observation
import UIKit

/// 반려동물 단위 iCloud 공유 (ADR-0002, FR-SHR-01~07).
/// 공개 접근은 끄고(초대한 사람만 수락), 참여자 권한은 편집 가능(.readWrite) 또는 보기만(.readOnly)이다.
@MainActor
final class ShareService {
    enum Role: Equatable {
        case notShared, owner, editor, viewer
    }

    struct ParticipantInfo: Identifiable {
        let id: String
        let name: String
        let role: Role
        let status: CKShare.ParticipantAcceptanceStatus
        let isCurrentUser: Bool
    }

    /// 앱 수준 초대 만료(일). CloudKit에는 만료 기능이 없어 소유자 기기에서 대기 중인 참여자를 정리한다 (FR-SHR-04).
    static let inviteExpiryDays = 7

    private let persistence: PersistenceController
    private let defaults: UserDefaults

    init(persistence: PersistenceController, defaults: UserDefaults) {
        self.persistence = persistence
        self.defaults = defaults
    }

    var isAvailable: Bool {
        if case .cloudKit = persistence.mode { return true }
        return false
    }

    var cloudContainer: CKContainer? {
        guard case .cloudKit(let identifier, _) = persistence.mode else { return nil }
        return CKContainer(identifier: identifier)
    }

    func existingShare(for pet: CDPet) -> CKShare? {
        guard isAvailable else { return nil }
        return (try? persistence.container.fetchShares(matching: [pet.objectID]))?[pet.objectID]
    }

    func role(for pet: CDPet) -> Role {
        guard let share = existingShare(for: pet) else { return .notShared }
        if persistence.isShared(pet) {
            return share.currentUserParticipant?.permission == .readWrite ? .editor : .viewer
        }
        return .owner
    }

    /// 새 공유를 만든다. 이미 있으면 그대로 돌려준다.
    func share(_ pet: CDPet) async throws -> CKShare {
        if let existing = existingShare(for: pet) { return existing }
        let (_, share, _) = try await persistence.container.share([pet], to: nil)
        share[CKShare.SystemFieldKey.title] = String(localized: "\(pet.displayName)의 꼬리노트")
        if let photo = pet.photo, let thumbnail = ImageProcessing.downscaled(photo, maxPixel: 256) {
            share[CKShare.SystemFieldKey.thumbnailImageData] = thumbnail
        }
        share.publicPermission = .none
        // 서버에 저장된 공유를 돌려줘야 한다. 저장 전 객체는 변경 태그가 낡아 공유 화면이 다시 저장할 때 충돌해 링크를 못 만든다.
        if let store = persistence.privateStore {
            return try await persistence.container.persistUpdatedShare(share, in: store)
        }
        return share
    }

    func participants(of share: CKShare) -> [ParticipantInfo] {
        share.participants.map { participant in
            // 링크로 초대해 아직 수락 전이면 이름이 빈 문자열로 와서 다음 후보로 넘긴다.
            let name = participant.userIdentity.nameComponents.map { PersonNameComponentsFormatter.localizedString(from: $0, style: .default) }?.nilIfBlank
                ?? participant.userIdentity.lookupInfo?.emailAddress?.nilIfBlank
                ?? participant.userIdentity.lookupInfo?.phoneNumber?.nilIfBlank
                ?? String(localized: "초대한 사람")
            let role: Role = participant.role == .owner ? .owner : (participant.permission == .readWrite ? .editor : .viewer)
            return ParticipantInfo(
                id: participant.participantID, name: name, role: role, status: participant.acceptanceStatus,
                isCurrentUser: participant == share.currentUserParticipant)
        }
    }

    /// 소유자: 공유 중지(참여자 기기에서 사라진다). 참여자: 공유에서 나가기.
    func stopSharing(_ pet: CDPet) async throws {
        guard let share = existingShare(for: pet) else { return }
        let store = persistence.isShared(pet) ? persistence.sharedStore : persistence.privateStore
        guard let store else { return }
        if persistence.isShared(pet) {
            try await persistence.container.purgeObjectsAndRecordsInZone(with: share.recordID.zoneID, in: store)
        } else if let container = cloudContainer {
            try await container.privateCloudDatabase.deleteRecord(withID: share.recordID)
        }
    }

    /// 초대 링크로 앱이 열렸을 때 공유를 수락한다 (UF-06).
    func accept(_ metadata: CKShare.Metadata) async throws {
        guard let store = persistence.sharedStore else { return }
        try await persistence.container.acceptShareInvitations(from: [metadata], into: store)
    }

    /// 7일 넘게 수락하지 않은 초대를 정리한다. 처음 대기 상태를 본 시각을 이 기기에 기억한다.
    func expireStaleInvites(for pet: CDPet, now: Date = Date()) async {
        guard role(for: pet) == .owner, let share = existingShare(for: pet), let store = persistence.privateStore else { return }
        var seen = defaults.dictionary(forKey: "pendingInviteSeen") as? [String: Date] ?? [:]
        var changed = false
        for participant in share.participants where participant.role != .owner {
            let key = "\(share.recordID.recordName)|\(participant.participantID)"
            guard participant.acceptanceStatus == .pending else {
                seen[key] = nil
                continue
            }
            let first = seen[key] ?? now
            seen[key] = first
            if now.timeIntervalSince(first) > Double(Self.inviteExpiryDays) * 86_400 {
                share.removeParticipant(participant)
                seen[key] = nil
                changed = true
            }
        }
        defaults.set(seen, forKey: "pendingInviteSeen")
        if changed {
            _ = try? await persistence.container.persistUpdatedShare(share, in: store)
        }
    }

    func pendingSince(share: CKShare, participantID: String) -> Date? {
        (defaults.dictionary(forKey: "pendingInviteSeen") as? [String: Date])?["\(share.recordID.recordName)|\(participantID)"]
    }
}
