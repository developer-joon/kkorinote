import CloudKit
import CoreData
import Foundation
import KkoriPersistence
import Observation

/// 동기화 상태 (FR-SYN-01/05, FR-SET-04). 사용자가 이해할 수 있는 문장으로 보여준다.
@Observable
final class SyncMonitor {
    enum State: Equatable {
        case localOnly
        case idle
        case syncing
        case failed(Problem)
    }

    nonisolated enum Problem: Equatable {
        case noAccount, quotaExceeded, network, permission, other

        var message: String {
            switch self {
            case .noAccount: String(localized: "iCloud에 로그인되어 있지 않아 이 기기에만 저장되고 있어요.")
            case .quotaExceeded: String(localized: "iCloud 저장 공간이 부족해 동기화가 멈췄어요. 이 기기의 기록은 안전해요.")
            case .network: String(localized: "인터넷에 연결되면 자동으로 동기화돼요.")
            case .permission: String(localized: "공유 권한이 바뀌어 일부 기록을 저장하지 못했어요. 설정 > 데이터 > 저장되지 않은 기록에서 내보낼 수 있어요.")
            case .other: String(localized: "동기화 중 문제가 생겼어요. 잠시 후 다시 시도할게요.")
            }
        }
    }

    private(set) var state: State
    private(set) var lastSuccess: Date?
    private(set) var accountChanged = false
    /// 계정 변경을 앱 전체 알림으로 한 번 알린다 (FR-SYN-04). 확인하면 꺼지고, 동기화 화면 안내는 남는다.
    var showsAccountChangeAlert = false
    /// 권한 때문에 거부된 레코드 이름을 받는다 (FR-SYN-03). AppEnvironment가 보관함에 옮긴다.
    @ObservationIgnored var onRejectedRecords: ((Set<String>) -> Void)?
    /// CKAccountChanged를 받았을 때. 계정 상태만 다시 확인돼도 오므로 AppEnvironment가 계정 식별값을 비교해 판단한다.
    @ObservationIgnored var onAccountChangedNotice: (() -> Void)?
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(container: NSPersistentCloudKitContainer, isCloudEnabled: Bool) {
        state = isCloudEnabled ? .idle : .localOnly
        guard isCloudEnabled else { return }
        observers.append(NotificationCenter.default.addObserver(
            forName: NSPersistentCloudKitContainer.eventChangedNotification, object: container, queue: .main) { [weak self] note in
            guard let event = note.userInfo?[NSPersistentCloudKitContainer.eventNotificationUserInfoKey] as? NSPersistentCloudKitContainer.Event else { return }
            let ended = event.endDate != nil
            let succeeded = event.succeeded
            let problem = event.error.map(Self.problem(for:))
            let rejected = Set(event.error.map(RejectedRecords.recordIDs(in:))?.map(\.recordName) ?? [])
            MainActor.assumeIsolated {
                guard let self else { return }
                if !ended {
                    self.state = .syncing
                } else if succeeded {
                    self.state = .idle
                    self.lastSuccess = Date()
                } else {
                    // 거부된 레코드가 있으면 다른 오류가 먼저 나열돼도 권한 문제로 안내한다.
                    self.state = .failed(rejected.isEmpty ? (problem ?? .other) : .permission)
                    Analytics.track(.syncError)
                    if !rejected.isEmpty { self.onRejectedRecords?(rejected) }
                }
            }
        })
        observers.append(NotificationCenter.default.addObserver(forName: .CKAccountChanged, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.onAccountChangedNotice?() }
        })
    }

    /// 계정 식별값 비교(실행 시, CKAccountChanged 수신 시)로 계정 변경을 알게 됐을 때.
    func markAccountChanged() {
        guard !accountChanged else { return }
        accountChanged = true
        showsAccountChangeAlert = true
    }

    nonisolated static func problem(for error: Error) -> Problem {
        guard let ckError = error as? CKError else { return .other }
        switch ckError.code {
        case .notAuthenticated: return .noAccount
        case .quotaExceeded: return .quotaExceeded
        case .networkFailure, .networkUnavailable, .serviceUnavailable, .requestRateLimited, .zoneBusy: return .network
        case .permissionFailure, .participantMayNeedVerification: return .permission
        case .partialFailure:
            let inner = (ckError.partialErrorsByItemID ?? [:]).values.first
            return inner.map(problem(for:)) ?? .other
        default: return .other
        }
    }
}
