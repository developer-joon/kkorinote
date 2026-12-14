import CloudKit
import CoreData
import KkoriDomain
import KkoriPersistence
import OSLog
import SwiftUI
import UIKit

/// 반려동물 공유 관리 (S-80). 소유자는 초대·권한 변경·공유 중지, 참여자는 나가기.
struct PetSharingView: View {
    @ObservedObject var pet: CDPet
    @Environment(AppEnvironment.self) private var env
    @Environment(\.dismiss) private var dismiss
    @State private var share: CKShare?
    @State private var role: ShareService.Role = .notShared
    @State private var presentingController = false
    @State private var working = false
    @State private var confirmStop = false
    @State private var errorMessage: String?

    var body: some View {
        List {
            if !env.sharing.isAvailable {
                Section {
                    Label("iCloud에 로그인해야 함께 돌보기를 쓸 수 있어요.", systemImage: "icloud.slash")
                }
            } else {
                Section {
                    Text(roleDescription).foregroundStyle(.secondary)
                }
                if let share {
                    Section("함께 돌보는 사람") {
                        ForEach(env.sharing.participants(of: share)) { participant in
                            HStack {
                                VStack(alignment: .leading) {
                                    Text(participant.isCurrentUser ? String(localized: "\(participant.name) (나)") : participant.name)
                                    Text(roleTitle(participant.role)).font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                statusLabel(participant, share: share)
                            }
                        }
                    }
                }
                Section {
                    switch role {
                    case .notShared:
                        Button("사람 초대하기", systemImage: "person.badge.plus") { startSharing() }.disabled(working)
                    case .owner:
                        Button("초대·권한 관리", systemImage: "person.2.badge.gearshape") { presentingController = true }
                        Button("공유 중지", role: .destructive) { confirmStop = true }
                    case .editor, .viewer:
                        Button("공유에서 나가기", role: .destructive) { confirmStop = true }
                    }
                } footer: {
                    Text("초대받은 사람만 링크로 참여할 수 있고, 7일 안에 수락하지 않으면 초대가 만료돼요. 기록은 소유자의 iCloud에 저장돼요.")
                }
            }
        }
        .navigationTitle("함께 돌보기")
        .task { await reload() }
        .onChange(of: presentingController) { _, presenting in
            guard presenting else { return }
            presentingController = false
            if let share, let container = env.sharing.cloudContainer {
                CloudSharingPresenter.present(share: share, container: container) { Task { await reload() } }
            }
        }
        .confirmationDialog(role == .owner ? "공유를 중지할까요?" : "공유에서 나갈까요?", isPresented: $confirmStop, titleVisibility: .visible) {
            Button(role == .owner ? "공유 중지" : "나가기", role: .destructive) { stop() }
        } message: {
            Text(role == .owner
                 ? "함께 돌보던 사람의 기기에서 \(pet.displayName)의 기록이 사라져요. 내 기록은 그대로 남아요."
                 : "이 기기에서 \(pet.displayName)의 기록이 사라져요. 필요하면 먼저 데이터를 내보내 주세요.")
        }
        .alert("문제가 생겼어요", isPresented: .constant(errorMessage != nil)) { Button("확인") { errorMessage = nil } } message: {
            Text(errorMessage ?? "")
        }
    }

    private var roleDescription: String {
        switch role {
        case .notShared: String(localized: "가족이나 펫시터를 초대하면 \(pet.displayName)의 기록을 함께 보고 남길 수 있어요.")
        case .owner: String(localized: "내가 공유를 시작한 반려동물이에요.")
        case .editor: String(localized: "기록을 보고 남길 수 있도록 공유받았어요.")
        case .viewer: String(localized: "보기만 가능하도록 공유받았어요.")
        }
    }

    private func roleTitle(_ role: ShareService.Role) -> String {
        switch role {
        case .owner: String(localized: "소유자")
        case .editor: String(localized: "편집 가능")
        case .viewer, .notShared: String(localized: "보기만")
        }
    }

    @ViewBuilder
    private func statusLabel(_ participant: ShareService.ParticipantInfo, share: CKShare) -> some View {
        switch participant.status {
        case .accepted: StatusLabel(text: "참여 중", systemImage: "checkmark", tone: .success)
        case .pending:
            if let since = env.sharing.pendingSince(share: share, participantID: participant.id) {
                let expires = since.addingTimeInterval(Double(ShareService.inviteExpiryDays) * 86_400)
                StatusLabel(text: "\(expires.formatted(date: .abbreviated, time: .omitted))까지 대기", systemImage: "clock", tone: .warning)
            } else {
                StatusLabel(text: "수락 대기", systemImage: "clock", tone: .warning)
            }
        case .removed: StatusLabel(text: "제외됨", systemImage: "xmark", tone: .neutral)
        default: EmptyView()
        }
    }

    private func reload() async {
        await env.sharing.expireStaleInvites(for: pet)
        share = env.sharing.existingShare(for: pet)
        role = env.sharing.role(for: pet)
    }

    private func startSharing() {
        working = true
        Task {
            defer { working = false }
            do {
                share = try await env.sharing.share(pet)
                Analytics.track(.shareInviteStarted)
                role = .owner
                presentingController = true
            } catch {
                errorMessage = String(localized: "공유를 만들지 못했어요. iCloud 연결을 확인해 주세요.")
            }
        }
    }

    private func stop() {
        Task {
            do {
                let leaving = role != .owner
                try await env.sharing.stopSharing(pet)
                if leaving { dismiss() } else { await reload() }
            } catch {
                errorMessage = String(localized: "잠시 후 다시 시도해 주세요.")
            }
        }
    }
}

/// 시스템 공유 관리 화면. 공개 접근 없이 초대한 사람만, 편집/보기만 권한을 고를 수 있다.
/// SwiftUI `.sheet` 안에 넣으면 이 컨트롤러가 나타나지 않아 UIKit으로 직접 띄운다.
@MainActor
enum CloudSharingPresenter {
    /// 컨트롤러의 delegate는 weak라서 화면이 떠 있는 동안 여기서 붙잡아 둔다.
    private static var activeDelegate: Delegate?

    static func present(share: CKShare, container: CKContainer, onChange: @escaping () -> Void) {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard var top = scene?.keyWindow?.rootViewController else { return }
        while let presented = top.presentedViewController { top = presented }

        let delegate = Delegate(share: share, onChange: onChange)
        activeDelegate = delegate
        let controller = UICloudSharingController(share: share, container: container)
        controller.availablePermissions = [.allowPrivate, .allowReadWrite, .allowReadOnly]
        controller.delegate = delegate
        if let popover = controller.popoverPresentationController { // iPad
            popover.sourceView = top.view
            popover.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
            popover.permittedArrowDirections = []
        }
        top.present(controller, animated: true)
    }

    final class Delegate: NSObject, UICloudSharingControllerDelegate {
        let share: CKShare
        let onChange: () -> Void
        init(share: CKShare, onChange: @escaping () -> Void) {
            self.share = share
            self.onChange = onChange
        }

        func itemTitle(for csc: UICloudSharingController) -> String? {
            share[CKShare.SystemFieldKey.title] as? String
        }

        func itemThumbnailData(for csc: UICloudSharingController) -> Data? {
            share[CKShare.SystemFieldKey.thumbnailImageData] as? Data
        }

        func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: Error) {
            // 원인 추적용: 오류 종류와 코드만 남긴다(이름·메모 없음).
            let nsError = error as NSError
            Logger(subsystem: "ai.breadlab.kkorinote", category: "sharing")
                .error("share save failed: \(nsError.domain, privacy: .public) \(nsError.code, privacy: .public) \(String(describing: nsError.userInfo[NSUnderlyingErrorKey]), privacy: .public)")
        }
        func cloudSharingControllerDidSaveShare(_ csc: UICloudSharingController) { onChange() }
        func cloudSharingControllerDidStopSharing(_ csc: UICloudSharingController) { onChange() }
    }
}

/// 설정 > 동기화 상태 (S-92).
struct SyncStatusView: View {
    @Environment(AppEnvironment.self) private var env

    var body: some View {
        List {
            Section {
                switch env.sync.state {
                case .localOnly:
                    Label("이 기기에만 저장 중", systemImage: "iphone")
                    Text(SyncMonitor.Problem.noAccount.message).foregroundStyle(.secondary)
                case .idle:
                    Label("최신 상태", systemImage: "checkmark.icloud")
                case .syncing:
                    Label("동기화 중", systemImage: "arrow.triangle.2.circlepath.icloud")
                case .failed(let problem):
                    Label("동기화 문제", systemImage: "exclamationmark.icloud")
                    Text(problem.message).foregroundStyle(.secondary)
                }
                if let last = env.sync.lastSuccess {
                    LabeledContent("마지막 동기화") { Text(last, format: .relative(presentation: .named)) }
                }
            }
            if env.sync.accountChanged {
                Section {
                    Text("iCloud 계정이 바뀌었어요. 앱을 다시 열면 새 계정 기준으로 동기화돼요. 이전 계정의 기록은 다른 계정과 섞이지 않아요.")
                    NavigationLink("전체 데이터 내보내기") { DataSettingsView() }
                }
            }
        }
        .navigationTitle("동기화")
    }
}
