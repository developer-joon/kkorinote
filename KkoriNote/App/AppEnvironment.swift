import WidgetKit
import CloudKit
import CoreData
import Foundation
import KkoriDomain
import KkoriPersistence
import Observation

/// 앱 전역 의존성. 화면은 이 객체를 통해 저장소·설정·권한에 접근한다(테스트·미리보기에서 교체 가능).
@Observable
final class AppEnvironment {
    let persistence: PersistenceController
    let settings: AppSettings
    @ObservationIgnored private let basePermissions: WritePermissionChecking
    /// 전체 삭제 유예 중이면 삭제 예정 시각. 이 동안 앱은 읽기 전용이다 (FR-SET-06).
    private(set) var deletionDueDate: Date?
    let toasts = ToastCenter()
    let adConsent = AdConsent()
    @ObservationIgnored private var adsPrepared = false
    let network = NetworkMonitor()
    /// 광고 제거 구매 여부. PurchaseService가 갱신한다. 마지막 값을 기억해 오프라인 실행에서도 유지한다.
    var adsRemoved = false
    /// 광고를 보여줘도 되는 상태. 유예 중에는 판매·광고를 하지 않는다.
    var adsAllowed: Bool { !adsRemoved && settings.adsRemotelyEnabled && deletionDueDate == nil }
    @ObservationIgnored private(set) var purchases: PurchaseService!
    let iCloudAvailable: Bool
    @ObservationIgnored private(set) var notifications: NotificationService!
    @ObservationIgnored private var observers: [NSObjectProtocol] = []

    init(persistence: PersistenceController, settings: AppSettings, iCloudAvailable: Bool) {
        self.persistence = persistence
        self.settings = settings
        self.iCloudAvailable = iCloudAvailable
        if case .cloudKit = persistence.mode {
            basePermissions = CloudKitPermissions(controller: persistence)
        } else {
            basePermissions = AllowAllPermissions()
        }
        sync = SyncMonitor(container: persistence.container, isCloudEnabled: {
            if case .cloudKit = persistence.mode { return true }
            return false
        }())
        adsRemoved = settings.adsRemoved
        purchases = PurchaseService { [unowned self] value in
            if self.adsRemoved != value {
                self.adsRemoved = value
                self.settings.adsRemoved = value
            }
        }
        sharing = ShareService(persistence: persistence, defaults: settings.defaults)
        unsavedRecordCount = unsavedRecords.load().count
        sync.onRejectedRecords = { [unowned self] names in self.keepRejectedRecords(names) }
        sync.onAccountChangedNotice = { [unowned self] in self.checkAccountIdentity() }
        if case .inMemory = persistence.mode {} else { checkAccountIdentity() }
        notifications = NotificationService(env: self)
        notifications.extraPlanners = [{ [unowned self] now in try ScheduleNotifications.plan(env: self, now: now) }]
        observeChanges()
    }

    /// 저장·원격 변경이 생기면 중복을 정리하고 알림을 다시 계산한다.
    private func observeChanges() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .NSManagedObjectContextDidSave, object: persistence.viewContext, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.notifications.scheduleSoon()
                WidgetCenter.shared.reloadAllTimelines()
            }
        })
        observers.append(center.addObserver(forName: .NSPersistentStoreRemoteChange, object: persistence.container.persistentStoreCoordinator, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.handleRemoteChange() }
        })
        for name in [Notification.Name.NSSystemTimeZoneDidChange, .NSSystemClockDidChange, .NSCalendarDayChanged] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.notifications.scheduleSoon() }
            })
        }
    }

    private func handleRemoteChange() {
        mergeExtensionChanges()
        try? Deduplicator.run(in: context)
        notifications.scheduleSoon()
    }

    /// 위젯·단축어(다른 프로세스)가 저장한 변경을 화면에 반영한다(영구 이력 기반).
    func mergeExtensionChanges() {
        let key = "historyToken"
        let defaults = settings.defaults
        let token = defaults.data(forKey: key).flatMap { try? NSKeyedUnarchiver.unarchivedObject(ofClass: NSPersistentHistoryToken.self, from: $0) }
        let request = NSPersistentHistoryChangeRequest.fetchHistory(after: token)
        if let fetch = NSPersistentHistoryTransaction.fetchRequest {
            fetch.predicate = NSPredicate(format: "author == %@", "extension")
            request.fetchRequest = fetch
        }
        let background = persistence.container.newBackgroundContext()
        let transactions = (try? background.execute(request) as? NSPersistentHistoryResult)?.result as? [NSPersistentHistoryTransaction] ?? []
        for transaction in transactions {
            context.mergeChanges(fromContextDidSave: transaction.objectIDNotification())
        }
        if let last = transactions.last?.token, let data = try? NSKeyedArchiver.archivedData(withRootObject: last, requiringSecureCoding: true) {
            defaults.set(data, forKey: key)
        }
    }

    /// 앱이 활성화될 때: 삭제 유예 확인, 휴지통 정리, 알림 재계산.
    func didBecomeActive() async {
        mergeExtensionChanges()
        Analytics.markInstall()
        Task { await Analytics.flush(gateway: RemoteConfig.baseURL) }
        Task { await RemoteConfig.refresh(settings: settings) }
        await checkDeletion()
        await purchases.refresh()
        Task { await prepareAds() }
        try? trash.purge()
        TemporaryFiles.purge()
        await notifications.reschedule()
    }

    /// 실행마다 한 번: 광고 동의(유럽·영국·스위스)를 확인하고, 광고를 요청해도 될 때만 SDK를 시작한다.
    /// 동의 화면을 기다리는 동안 다른 활성화 작업을 막지 않도록 따로 실행한다.
    private func prepareAds() async {
        guard !adsPrepared, adsAllowed, AdBanner.unitID(for: .settings) != nil else { return }
        adsPrepared = true
        await adConsent.gather()
        if adConsent.canRequestAds { AdSDK.startIfNeeded() }
    }

    @ObservationIgnored private(set) var sharing: ShareService!
    let sync: SyncMonitor
    /// 공유 초대 수락 결과 안내.
    var shareAcceptanceMessage: String?
    /// 계정 변경 알림에서 "전체 데이터 내보내기"를 고르면 데이터 화면을 연다.
    var showingDataSettings = false

    // MARK: - 저장되지 않은 기록 (FR-SYN-03)

    /// 보관함에 있는 기록 수. 데이터 설정 화면의 메뉴 표시에 쓴다.
    private(set) var unsavedRecordCount = 0

    /// 이 기기에만 두는 파일. iCloud 동기화 대상이 아니다(기기 백업에는 포함).
    var unsavedRecords: UnsavedRecordStore {
        UnsavedRecordStore(directory: URL.applicationSupportDirectory.appending(path: "Unsaved", directoryHint: .isDirectory))
    }

    /// 공유 권한이 바뀌어 거부된 기록의 사본을 보관함에 옮긴다. 원본은 공유가 끝나면 사라질 수 있다.
    /// 이번 실행에서 이미 처리한 레코드. Core Data가 실패한 내보내기를 다시 시도할 때마다 같은 이름이 온다.
    @ObservationIgnored private var handledRejectedNames: Set<String> = []

    func keepRejectedRecords(_ recordNames: Set<String>) {
        let names = recordNames.subtracting(handledRejectedNames)
        guard !names.isEmpty else { return }
        handledRejectedNames.formUnion(names)
        let entries = RejectedRecords.entries(forRecordNames: names, controller: persistence)
        guard let added = try? unsavedRecords.add(entries, at: Date()), added > 0 else { return }
        unsavedRecordCount = unsavedRecords.load().count
        toasts.show(Toast(message: String(localized: "저장되지 않은 기록 \(added)개를 보관함에 옮겼어요. 설정 > 데이터에서 볼 수 있어요.")))
    }

    func clearUnsavedRecords() throws {
        try unsavedRecords.clear()
        unsavedRecordCount = 0
    }

    // MARK: - iCloud 계정 변경 (FR-SYN-04)

    /// 지난 확인 때의 계정 식별값과 비교한다. 실행 시(꺼져 있는 동안의 변경)와 CKAccountChanged 수신 시 부른다.
    private func checkAccountIdentity() {
        let key = "iCloudIdentity"
        let current = AccountIdentity.archive(FileManager.default.ubiquityIdentityToken)
        let defaults = settings.defaults
        if AccountIdentity.changed(previous: defaults.data(forKey: key), current: current) {
            sync.markAccountChanged()
        }
        defaults.set(current, forKey: key)
    }

    var permissions: WritePermissionChecking {
        deletionDueDate == nil ? basePermissions : ReadOnlyPermissions()
    }

    var context: NSManagedObjectContext { persistence.viewContext }
    var account: AccountSettingsRepository { AccountSettingsRepository(context: context, store: persistence.privateStore) }
    var pets: PetRepository { PetRepository(context: context, permissions: permissions) }
    var entries: EntryRepository { EntryRepository(context: context, permissions: permissions) }
    var medications: MedicationRepository { MedicationRepository(context: context, permissions: permissions) }
    var doses: DoseRepository { DoseRepository(context: context, permissions: permissions) }
    var trash: TrashRepository { TrashRepository(context: context) }
    var appointments: AppointmentRepository { AppointmentRepository(context: context, permissions: permissions) }
    var providers: ProviderRepository { ProviderRepository(context: context, permissions: permissions) }
    var reminders: ReminderRepository { ReminderRepository(context: context, permissions: permissions) }
    var attachments: AttachmentRepository { AttachmentRepository(context: context, permissions: permissions) }
    var tags: TagRepository { TagRepository(context: context, permissions: permissions) }

    func canWrite(_ object: NSManagedObject) -> Bool { permissions.canWrite(object) }

    // MARK: - 전체 삭제

    func requestDeletion() throws {
        try account.requestDeletion()
        deletionDueDate = try account.deletionDueDate()
    }

    func cancelDeletion() throws {
        try account.cancelDeletion()
        deletionDueDate = nil
    }

    /// 유예가 끝났으면 실제로 지운다. 오프라인이면 로컬부터 지우고 iCloud는 다음 연결 때 지워지도록 다시 시도한다.
    func checkDeletion() async {
        deletionDueDate = try? account.deletionDueDate()
        guard let due = deletionDueDate, Date() >= due else { return }
        do {
            try await DataDeletionService.execute(env: self)
        } catch {
            // 다음 실행 때 다시 시도한다. 유예 상태(읽기 전용)는 유지된다.
        }
    }

    /// 초대 링크로 실행됐을 때 (FR-ONB-08). 온보딩 중이면 소개를 건너뛰고 바로 기록 화면으로 간다.
    func acceptShare(_ metadata: CKShare.Metadata) async {
        do {
            try await sharing.accept(metadata)
            Analytics.track(.shareAccepted)
            let title = metadata.share[CKShare.SystemFieldKey.title] as? String ?? ""
            shareAcceptanceMessage = String(localized: "\(title) 공유에 참여했어요. 잠시 후 기록이 보여요.")
            if settings.onboardingStep != .done {
                settings.onboardingStep = .done
            }
        } catch {
            shareAcceptanceMessage = String(localized: "공유에 참여하지 못했어요. 초대받은 iCloud 계정인지 확인해 주세요.")
        }
    }

    /// 삭제 후 기기 설정을 처음 상태로.
    func resetLocalState() {
        deletionDueDate = nil
        settings.onboardingStep = .intro
        settings.onboardingPetID = nil
        settings.selectedPetID = nil
        settings.caregiverName = ""
        settings.analyticsEnabled = false
    }

    static func live() -> AppEnvironment {
        let info = Bundle.main.infoDictionary ?? [:]
        let appGroup = info["KkoriAppGroup"] as? String ?? ""
        let containerID = info["KkoriCloudKitContainer"] as? String ?? ""
        let defaults = UserDefaults(suiteName: appGroup) ?? .standard
        let directory = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroup)?
            .appending(path: "Store", directoryHint: .isDirectory)
            ?? URL.applicationSupportDirectory.appending(path: "Store", directoryHint: .isDirectory)
        // iCloud에 로그인되어 있지 않으면 같은 파일을 로컬 전용으로 연다. 나중에 로그인하면 다음 실행부터 동기화된다.
        let iCloudAvailable = FileManager.default.ubiquityIdentityToken != nil
        let mode: PersistenceController.Mode = iCloudAvailable && !containerID.isEmpty
            ? .cloudKit(containerIdentifier: containerID, directory: directory)
            : .local(directory: directory)
        #if DEBUG
        // Production 배포 전 스키마 준비(런북 §1.2): 스킴 실행 인자 -KkoriInitCloudKitSchema
        if ProcessInfo.processInfo.arguments.contains("-KkoriInitCloudKitSchema"), iCloudAvailable, !containerID.isEmpty {
            do {
                try PersistenceController.initializeCloudKitSchema(containerIdentifier: containerID)
                print("KkoriInitCloudKitSchema: done")
            } catch {
                print("KkoriInitCloudKitSchema: failed \(error)")
            }
        }
        #endif
        let env = AppEnvironment(persistence: PersistenceController(mode: mode), settings: AppSettings(defaults: defaults), iCloudAvailable: iCloudAvailable)
        // 앱 프로세스에서 실행되는 App Intent는 앱의 저장소를 그대로 쓴다.
        let persistence = env.persistence
        SharedStore.controllerProvider = { persistence }
        return env
    }

    #if DEBUG
    /// SwiftUI 미리보기 전용. 샘플 데이터(PreviewData)가 Debug에만 있어 함께 묶는다.
    static func preview(onboarded: Bool = true) -> AppEnvironment {
        let defaults = UserDefaults(suiteName: "preview.\(UUID().uuidString)")!
        let settings = AppSettings(defaults: defaults)
        settings.onboardingStep = onboarded ? .done : .intro
        settings.caregiverName = "엄마"
        let env = AppEnvironment(persistence: PersistenceController(mode: .inMemory), settings: settings, iCloudAvailable: false)
        if onboarded { PreviewData.populate(env) }
        return env
    }
    #endif
}
